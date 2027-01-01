# frozen_string_literal: true

# Teams: a player creates one from the account page and is its captain (one accepted team per player). Each has a public
# page (/teams/:slug), which its captain edits; so may a site admin, to correct what should not be public.
class TeamsController < ApplicationController
  layout "application"
  allow_unauthenticated_access only: :show
  rate_limit to: 5, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_to account_path(section: "team"), alert: t("flash.alert.try_again_later") }

  before_action :load_team, except: :create
  before_action :require_editor, only: %i[edit update]
  helper_method :team_editor?

  def show
    @page = Teams::Page.new(@team, current_user)
  end

  def edit; end

  def create
    return back_to_team alert: t("teams.flash.already_in_a_team") if current_user.team_membership

    team = create_team(params.expect(team: [:name])[:name])
    back_to_team bell_notice: t("teams.flash.created", name: team.name)
  rescue ActiveRecord::RecordInvalid => e
    back_to_team alert: e.record.errors.full_messages.to_sentence
  rescue ActiveRecord::RecordNotUnique # the name or the address went to another team in the same instant
    retry
  end

  # A new logo and a new banner are two reads of pictures, the work of the upload, not an N+1.
  def update
    return refused unless Prosopite.pause { save_in_turn(page_params) }

    redirect_to team_path(@team, locale: params[:locale]), bell_notice: t("teams.page.saved")
  rescue ActiveRecord::RecordNotUnique # another team took the name in the same instant
    @team.errors.add(:name, :taken)
    refused
  end

  private

  def create_team(name)
    Team.transaction do
      User.lock(Round::STEP_LOCK).find(current_user.id) # an invitation accepted in the same instant waits for this
      Team.create!(name: name, owner: current_user).tap do |team|
        team.memberships.create!(user: current_user, status: "accepted")
      end
    end
  end

  def load_team
    @team = Team.with_attached_logo.with_attached_banner.find_by!(slug: params.expect(:slug))
  end

  def team_editor? = current_user.present? && (@team.owned_by?(current_user) || current_user.admin?)

  def require_editor
    raise ActiveRecord::RecordNotFound unless team_editor?
  end

  # In turn with whoever joins or leaves, the captain asked again: the place may have passed to somebody else meanwhile.
  def save_in_turn(attributes)
    @team.with_lock do
      require_editor
      @team.assign_attributes(attributes)
      changed = @team.changed + @team.attachment_changes.keys
      @team.save.tap { |saved| write_down(changed) if saved && changed.any? }
    end
  end

  def write_down(changed) = Audit.record("team_page_changed", subject: @team, changed: changed)

  def refused = render(:edit, status: :unprocessable_content)

  # A file left empty keeps the logo or banner already there.
  def page_params
    attributes = params.expect(team: [:name, :location, :description, :logo, :banner, { links: Team::LINKS }])
    %w[logo banner].each do |picture|
      attributes.delete(picture) unless attributes[picture].is_a?(ActionDispatch::Http::UploadedFile)
    end
    attributes
  end

  def back_to_team(**flash)
    redirect_to account_path(locale: params[:locale], section: "team"), **flash
  end
end

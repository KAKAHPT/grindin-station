# frozen_string_literal: true

# Joining a team: a player requests a place (the captain, its owner, accepts), a captain invites a player by handle (the
# player accepts); either side declines, a member leaves, a captain removes a member.
class TeamMembershipsController < ApplicationController
  rate_limit to: 20, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_to account_path(section: "team"), alert: t("flash.alert.try_again_later") }

  # The team or the place ended since the page was drawn.
  rescue_from(ActiveRecord::RecordNotFound) { changed_meanwhile }
  before_action :load_membership, only: %i[update destroy]

  def create
    team = Team.find(params.expect(:team_id))
    membership = inviting? ? invite(team) : request_place(team)
    return failed(membership) unless membership.persisted?

    notify(membership)
    back_to_team bell_notice: t("teams.flash.#{membership.status}", name: team.name)
  end

  # Accepting: the captain on a request, the player on an invitation.
  def update
    in_turn do
      next not_allowed unless accepter == current_user
      next failed(@membership) unless @membership.update(status: "accepted")

      notify_accepted
      back_to_team bell_notice: said(mine? ? :accepted : :let_in)
    end
  end

  # Declining, leaving, removing or taking an invitation back: the player or the team's captain. The captain's place
  # passes to the next one, or the team goes with its last member.
  def destroy
    in_turn do
      next not_allowed unless mine? || @team.owned_by?(current_user)

      done = said(ENDED.fetch(@membership.status).fetch(mine? ? 0 : 1))
      @membership.destroy!
      @team.hand_over! if @membership.accepted? && @team.owned_by?(@membership.user)
      back_to_team bell_notice: done
    end
  end

  # What the notice says when a place ends: by the player, by the captain.
  ENDED = { "accepted" => %i[left removed], "requested" => %i[request_cancelled request_declined],
            "invited" => %i[invitation_declined invitation_cancelled] }.freeze
  private_constant :ENDED

  private

  # One at a time: the team, then the player (one team each), then the place, read again. A button drawn when the place
  # was something else (was) does nothing: Cancel invitation must not remove a player who accepted meanwhile.
  def in_turn
    @team.with_lock do
      User.lock(Round::STEP_LOCK).find(@membership.user_id)
      @membership.lock!
      params[:was].present? && params[:was] != @membership.status ? changed_meanwhile : yield
    end
  end

  def not_allowed = back_to_team(alert: t("flash.alert.not_allowed"))

  def changed_meanwhile = back_to_team(alert: t("teams.flash.changed"))

  def said(what) = t("teams.flash.#{what}", name: @team.name, player: @membership.user.display_name)

  def request_place(team)
    return refused(:already_in_a_team) if current_user.team_membership

    give_place(team, current_user, "requested")
  end

  def invite(team)
    return refused(:not_owner) unless team.owned_by?(current_user)

    user = invited_user(team) or return refused(:no_such_handle)
    give_place(team, user, "invited")
  end

  def inviting? = params[:handle].present? || params[:user_id].present?

  # Picked from the list of names; else the @handle typed, of anyone whose profile the captain may open.
  def invited_user(team)
    id, handle = params.values_at(:user_id, :handle)
    return People::TeamPlace.new(team, current_user).users.find_by(id: id) if id.present?

    user = User.find_by(handle: handle.to_s.strip.delete_prefix("@").downcase)
    user if user&.profile_visible_to?(current_user)
  end

  def give_place(team, user, status)
    return refused(:already_here) if team.memberships.exists?(user: user)

    team.memberships.create(user: user, status: status)
  end

  def refused(error)
    TeamMembership.new.tap { |membership| membership.errors.add(:base, error) }
  end

  # The other side of the acceptance hears about it.
  def notify_accepted
    Notify.create_for([@membership.user_id, @team.owner_id] - [current_user.id],
                      kind: "team_accepted", subject: @membership)
  end

  def accepter
    @membership.status == "requested" ? @team.owner : @membership.user
  end

  def failed(membership)
    back_to_team alert: membership.errors.full_messages.to_sentence
  end

  def notify(membership)
    recipient = membership.status == "requested" ? membership.team.owner_id : membership.user_id
    Notify.create_for([recipient], kind: "team_#{membership.status}", subject: membership)
  end

  def mine? = @membership.user_id == current_user.id

  def load_membership
    @membership = TeamMembership.find(params.expect(:id))
    @team = @membership.team
  end

  def back_to_team(**flash)
    redirect_to account_path(locale: params[:locale], section: "team"), **flash
  end
end

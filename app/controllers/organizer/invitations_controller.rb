# frozen_string_literal: true

module Organizer
  # The invitations of an invitation-only event: the organizer picks an account by name (or by the full e-mail) from the
  # list under the field, invites it (an e-mail with the event's link goes out) and can take an invitation back. A text
  # sent without picking anybody shows who it finds, each with its own button.
  class InvitationsController < OrganizerController
    allow_roles :organizer

    rate_limit to: 120, within: 1.hour, only: :create, by: -> { current_user.id },
               with: -> { redirect_to invitations_path, alert: t("flash.alert.try_again_later") }

    def index
      @tournament = load_tournament
      @q = params[:q].to_s.strip
      @results = search(@q)
      @user_ids = Player.where(id: @results.pluck(:player_id)).pluck(:id, :user_id).to_h
      load_invited
    end

    # Inviting again sends the e-mail again.
    def create
      return redirect_to(invitations_path) if params[:player_id].blank?

      user = invitable_user
      return redirect_to(invitations_path, alert: t("invitations.no_account")) if user.nil?

      again = invite(user)
      redirect_to organizer_tournament_invitations_path(@load_tournament),
                  notice: t(again ? "invitations.sent_again" : "invitations.sent", name: user.name)
    end

    def destroy
      invitation = load_tournament.event_invitations.find(params.expect(:id))
      invitation.destroy!
      redirect_to invitations_path, notice: t("invitations.removed", name: invitation.user.name)
    end

    private

    def load_invited
      @invitations = @tournament.event_invitations.includes(:user).order(created_at: :desc)
      entries = @tournament.event_participants.joins(:player).pluck("players.user_id", :added_by_organizer)
      @registered = entries.to_set(&:first)
      # Who gave this event their e-mail: signed up, or the organizer typed it.
      @email_known = entries.reject(&:last).to_set(&:first)
    end

    def search(text)
      Registrations::PlayerSearch.new(@tournament, mode: nil, text: text).call
    end

    # Saves the invitation and sends its e-mail; true when the user was already invited. Sending again clears a
    # player's "I can't go".
    def invite(user)
      invitation = load_tournament.event_invitations.find_or_initialize_by(user: user)
      again = invitation.persisted?
      invitation.update!(invited_by: current_user, declined_at: nil, from_community: false)
      InvitationsMailer.invited(invitation).deliver_later
      again
    end

    # A private profile is invited only by someone who knows its e-mail (the search by e-mail that found it is sent
    # along) or who has it in the event or among its invitations already (not one sent from Community, which names a
    # hidden profile without its e-mail): an id alone, read elsewhere, is refused.
    def invitable_user
      user = Player.find_by(id: params.expect(:player_id))&.user
      return if user.nil? || user.anonymized_at

      user if user.visibility != "private" || known_here?(user)
    end

    def known_here?(user)
      user.email_address.casecmp?(params[:q].to_s.strip) ||
        load_tournament.event_invitations.exists?(user: user, from_community: false) ||
        load_tournament.event_participants.exists?(player: user.player)
    end

    def load_tournament
      @load_tournament ||= Tournament.staffed_by(current_user).with_attached_cover.find(params.expect(:tournament_id))
    end

    def invitations_path
      organizer_tournament_invitations_path(params.expect(:tournament_id), q: params[:q].presence)
    end
  end
end

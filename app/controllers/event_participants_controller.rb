# frozen_string_literal: true

class EventParticipantsController < ApplicationController # rubocop:disable Metrics/ClassLength -- the player's own entry
  include PublicEvent
  include DeckChoice

  rate_limit to: 30, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_to tournament_path(params[:tournament_id]), alert: t("flash.alert.try_again_later") }

  skip_before_action :require_authentication, only: %i[index]
  rescue_from(Registrations::Closed) do
    event = load_event
    redirect_to event, alert: t("flash.alert.registration_#{event.points_locked? ? 'closed' : 'shut'}")
  end
  rescue_from(Registrations::NotYetOpen) { redirect_to load_event, alert: t("flash.alert.registration_not_open_yet") }
  rescue_from(Registrations::Full) { redirect_to load_event, alert: t("flash.alert.registration_full") }
  rescue_from(Registrations::AlreadyEnrolled) { redirect_to load_event, alert: t("flash.alert.already_enrolled") }
  rescue_from(Registrations::JudgeOfEvent) { redirect_to load_event, alert: t("flash.alert.judge_of_event") }
  rescue_from(Registrations::NotInvited) { redirect_to load_event, alert: t("invitations.not_invited") }

  # Inside the app's modal frame it stays a modal; opened as a page it moved to /t/:slug/standings.
  def index
    @tournament = load_event
    unless turbo_frame_request_id == "modal"
      return redirect_to(play_standings_path(@tournament.slug, locale: params[:locale]))
    end

    @standings = EventParticipant.standings_for(@tournament, avatars: true)
    @standings_in_modal = true
    render layout: "modal"
  end

  # The old player page (a decklist field and Commander / Partner typed by hand) no longer opens (2026-12-13):
  # signing up is the event page's registration card, the deck its You card.
  def new
    redirect_to play_event_path(load_event.slug)
  end

  def edit
    redirect_to play_event_path(load_event.slug, anchor: "you")
  end

  def create
    event = load_event
    return redirect_to(event, alert: t("flash.alert.no_player")) if current_user.player.nil?

    @event_participant = new_entry(event)
    refusal = apply_deck_choice(@event_participant, link: @event_participant.decklist) ||
              (registration_errors unless entry_complete?)
    return redirect_to(event, alert: refusal) if refusal

    enroll(event)
  end

  def update
    @event = load_event
    return decklist_locked if decklist_locked?

    @event_participant = load_participant(@event)
    return not_registered if @event_participant.nil?
    return redirect_to(@event, alert: t("flash.alert.decklist_required")) if decklist_missing?

    @event_participant.assign_attributes(event_participant_params)
    refusal = apply_deck_choice(@event_participant, link: @event_participant.decklist)
    return redirect_to(back_to(@event), alert: refusal) if refusal

    save_entry
  end

  # M16: the player's own check-in, from the event page, while the window is open (Event#check_in_open?).
  def check_in
    @event = load_event
    participant = load_participant(@event)
    return redirect_to @event, alert: t("flash.alert.check_in_closed") unless check_in_open_to?(participant)
    return redirect_to back_to(@event), alert: t("flash.alert.check_in_needs_deck") if participant.check_in_needs_deck?

    return redirect_to @event, alert: t("flash.alert.check_in_closed") unless checked_in_turn?(participant)

    redirect_to back_to(@event), bell_notice: t("flash.notice.checked_in")
  end

  # The answer to the organizer's offer of a place off the waiting list (EventParticipant#offer_place!).
  def accept_invite
    @event = load_event
    participant = load_participant(@event)
    unless participant&.place_offered? && !@event.points_locked?
      return redirect_to @event, alert: t("flash.alert.waitlist_invite_gone")
    end

    @event.promote_from_waitlist!(participant)
    return redirect_to @event, alert: t("flash.alert.waitlist_invite_gone") unless participant.enrolled?

    redirect_to @event, bell_notice: t("flash.notice.waitlist_invite_accepted")
  end

  def decline_invite
    @event = load_event
    participant = load_participant(@event)
    return redirect_to @event, alert: t("flash.alert.waitlist_invite_gone") unless participant&.place_offered?

    participant.decline_place!
    redirect_to @event, bell_notice: t("flash.notice.waitlist_invite_declined")
  end

  # The invited player's "I can't go" (2026-12-17): only with an invitation still standing, before the event
  # starts and while the player is not in it.
  def decline_invitation
    @event = load_event
    # In turn with the registration, which holds the event too.
    declined =
      @event.with_lock do
        declinable_invitation&.tap { |invitation| Invitations::Decline.call(invitation, by: current_user) }
      end
    return redirect_to(@event, alert: t("flash.alert.not_invited_now")) if declined.nil?

    redirect_to @event, bell_notice: t("flash.bell.invitation_declined", event: @event.name)
  end

  def destroy
    @event = load_event
    @destroyed_participant = load_participant(@event)
    return not_registered if @destroyed_participant.nil?
    return redirect_to(@event, alert: t("flash.alert.event_finished")) if @event.finished?

    cancel_registration(@destroyed_participant)
    @event_participant = EventParticipant.new

    # Dropped from a /my-events ticket: back to that list, where the ticket now reads Dropped. Told for a few
    # seconds, never stored (2026-12-08).
    canceled = t("flash.bell.registration_canceled", event: @event.name)
    redirect_to back_to(@event), flash: { bell_notice: canceled }
  end

  private

  # What is done from a /my-events ticket (check-in, decklist, drop) comes back to that list.
  def back_to(event) = params[:from] == "my_events" ? my_events_path(locale: params[:locale]) : event

  # Before the swiss the registration is removed and the waitlist moves up; afterwards it is a drop. Before it, leaving
  # a circuit's final gives the seat there back either way.
  def cancel_registration(participant)
    before_start = false
    canceled =
      @event.with_lock do
        # Read again under the lock: the event may have started meanwhile, with a seat for this player.
        before_start = !@event.points_locked?
        before_start && !judges_wrote_about?(participant) && participant.destroy && @event.fill_from_waitlist!
        participant.destroyed?
      end
    Registrations::Drop.call(participant: participant, by: current_user) unless canceled
    decline_final_seat if before_start
  end

  # Round 1 was played and undone (Tournaments::TakeBackStart): leaving now is a drop, or the judges' notes and deck
  # checks would go with the registration.
  def judges_wrote_about?(participant)
    @event.registration_closed? && (participant.judge_notes.exists? || participant.deck_checks.exists?)
  end

  def check_in_open_to?(participant) = participant&.enrolled? && @event.check_in_open?

  # In turn with the start, which leaves out who is not checked in.
  def checked_in_turn?(participant)
    @event.with_lock { check_in_open_to?(participant.reload) && participant.update!(checked_in: true) }
  end

  def declinable_invitation
    return unless Invitations::Decline.open?(@event) && load_participant(@event).nil?

    @event.event_invitations.standing.find_by(user: current_user)
  end

  # In a circuit's final, giving one's place back before it starts is "I can't go" (spec call 5): the seat passes on
  # and the organizers are told. A player the organizer added without an invitation gets one marked declined, so Invite
  # never asks them again. Every other event cancels as before.
  def decline_final_seat
    return if @event.final_circuit.nil?

    invitation = @event.event_invitations.find_or_create_by!(user: current_user)
    Invitations::Decline.call(invitation, by: current_user)
  end

  # Players edit their decklist until the swiss starts; staff can still change it from the roster.
  def decklist_locked?
    @event.points_locked?
  end

  def decklist_locked
    redirect_to @event, alert: t("flash.alert.decklist_locked")
  end

  def decklist_missing?
    @event.decklist_required && event_participant_params[:decklist].blank? && params.dig(:event_participant,
                                                                                         :deck_id).blank?
  end

  # A second click on "cancel", or a page left open after canceling: there is no registration to act on.
  def not_registered
    redirect_to @event, alert: t("flash.alert.not_registered")
  end

  def terms_accepted?
    @event_participant.validate
    @event_participant.errors.exclude?(:accepted_terms)
  end

  # After terms_accepted? validated the entry: a commander that is not in the list is refused, not dropped.
  def commander_known? = @event_participant.errors.exclude?(:commander)

  def enroll(event)
    # Told in the notifications (bell) by Registrations::Enroll, not in a banner over the event page.
    entry = Registrations::Enroll.call(event: event, player: current_user.player, decklist: @event_participant.decklist,
                                       commander: @event_participant.commander)
    copy_deck_to(entry, from: @event_participant)
    redirect_to event
  rescue ActiveRecord::RecordInvalid => e
    @event_participant.errors.merge!(e.record.errors)
    redirect_to event, alert: registration_errors
  end

  # The deck is given after registering, also when the event requires one (asked before check-in).
  def entry_complete? = terms_accepted? && commander_known?

  def save_entry
    saved = @event_participant.save
  rescue ActiveRecord::InvalidForeignKey # the picked deck was removed meanwhile, on another device
    redirect_to back_to(@event), alert: t("decks.choice.not_yours")
  else
    # Told for a few seconds, never stored (2026-12-08).
    notice = t("flash.bell.decklist_saved", event: @event.name)
    return redirect_to(back_to(@event), flash: { bell_notice: notice }) if saved

    redirect_to back_to(@event), alert: registration_errors
  end

  # The inline form on the event page has no error list of its own: the messages travel as one alert.
  def registration_errors
    @event_participant.errors.map(&:message).uniq.to_sentence
  end

  def new_entry(event) = EventParticipant.new(event_participant_params.merge(event: event, player: current_user.player))

  # deck_id is accepted here so a form sending only the picked deck is valid, and stripped: DeckChoice reads it
  # from the player's own decks, it is never assigned from the request.
  def event_participant_params
    params.expect(event_participant: [
                    :accepted_terms,
                    :decklist,
                    :deck_id,
                    { commanders: [] }
                  ]).except(:deck_id)
  end

  def load_event
    ensure_public!(Tournament.find(params[:tournament_id]))
  end

  def load_participant(event)
    event.event_participants.find_by(player: current_user.player)
  end
end

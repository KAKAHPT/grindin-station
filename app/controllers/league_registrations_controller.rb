# frozen_string_literal: true

# A player signs up for a league from its page, and leaves it. An open-tables league takes players while it is
# in play too. Leaving before the start removes the registration; afterwards it is a drop (the games stay).
# The decklist (a Moxfield link) and the commanders are optional at sign-up and can be changed until the league
# ends (2026-12-08); they do not go to the profile.
class LeagueRegistrationsController < ApplicationController
  include DeckChoice

  include PublicEvent
  include SameMoment

  BACK_TABS = %w[about tables mine played standings feed].freeze

  before_action :load_league
  before_action :refuse_off_site, only: :create

  rate_limit to: 30, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_to league_path(params[:league_id]), alert: t("flash.alert.try_again_later") }

  { Registrations::Closed => "flash.alert.registration_shut", Registrations::Full => "flash.alert.registration_full",
    Registrations::NotYetOpen => "flash.alert.registration_not_open_yet",
    Registrations::AlreadyEnrolled => "flash.alert.already_enrolled",
    Registrations::JudgeOfEvent => "flash.alert.judge_of_event",
    Registrations::NotInvited => "invitations.not_invited" }.each do |error, key|
    rescue_from(error) { redirect_to back, alert: t(key) }
  end

  def create # rubocop:disable Metrics/AbcSize
    return redirect_to(back, alert: t("flash.alert.no_player")) if current_user.player.nil?
    return redirect_to(back, alert: t("leagues.registration.accept_terms")) unless params[:accepted_terms] == "1"

    deck = deck_entry
    refusal = apply_deck_choice(deck, link: deck.decklist)
    return redirect_to(back, alert: refusal) if refusal
    return redirect_to(back, alert: deck_errors(deck)) unless deck_valid?(deck)

    participant = Registrations::Enroll.call(event: @league, player: current_user.player, decklist: deck.decklist,
                                             commander: deck.commander)
    copy_deck_to(participant, from: deck)
    redirect_to back, bell_notice: registered_notice(participant)
  end

  def update # rubocop:disable Metrics/AbcSize
    participant = own_registration
    return redirect_to(back, alert: t("flash.alert.not_registered")) if participant.nil? || participant.dropped?
    return redirect_to(back, alert: t("leagues.registration.deck_closed")) if @league.finished?

    participant.assign_attributes(deck_params)
    refusal = apply_deck_choice(participant, link: participant.decklist)
    return redirect_to(back, alert: refusal) if refusal

    saved = t("flash.bell.decklist_saved", event: @league.name)
    return redirect_to(back, flash: { bell_notice: saved }) if participant.save

    redirect_to back, alert: participant.errors.map(&:message).uniq.to_sentence
  end

  def destroy # rubocop:disable Metrics/AbcSize
    participant = own_registration
    return redirect_to(back, alert: t("flash.alert.not_registered")) if participant.nil? || participant.dropped?

    Leagues::Leave.call(league: @league, participant: participant, by: current_user)
    Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
    redirect_to back, flash: { bell_notice: t("flash.bell.left_league", event: @league.name) }
  rescue Leagues::Tables::NotAllowed => e
    redirect_to back, alert: t("leagues.tables.not_allowed.#{e.message}")
  end

  private

  # A league registered on Discord takes its players there (/register), never here; an online league registered in
  # its Discord server or another way says so on its page (owner, 2026-12-17).
  def refuse_off_site
    return if @league.registers_on_site?

    reason = @league.registers_with_bot? ? "registration_closed_here" : "not_here"
    redirect_to back, alert: t("leagues.registration.#{reason}")
  end

  def own_registration = current_user.player && @league.event_participants.find_by(player: current_user.player)

  def registered_notice(participant)
    return t("leagues.registration.notices.registered") unless participant.waitlisted?

    t("flash.notice.registration_waitlisted", position: participant.waitlist_position)
  end

  def deck_params
    params.fetch(:event_participant, {}).permit(:decklist, commanders: [])
  end

  # The sign-up's decklist and commanders, checked before the entry is made: a link that is not Moxfield's or a
  # commander outside the list refuses the sign-up with the reason.
  def deck_entry = EventParticipant.new(deck_params)

  def deck_valid?(deck)
    deck.validate
    deck.errors.exclude?(:decklist) && deck.errors.exclude?(:commander)
  end

  def deck_errors(entry)
    entry.errors.select { |error| %i[decklist commander].include?(error.attribute) }.map(&:message).uniq.to_sentence
  end

  def load_league
    @league = ensure_public!(League.find(params.expect(:league_id)))
  end

  # Leaving from a /my-events ticket comes back to that list.
  def page_again = back

  def back
    return my_events_path(locale: params[:locale]) if params[:from] == "my_events"

    # The tab the form was on (leagues/_registration), so the page comes back refreshed in place where it was.
    league_path(@league.slug, tab: (params[:tab] if BACK_TABS.include?(params[:tab])), locale: params[:locale])
  end
end

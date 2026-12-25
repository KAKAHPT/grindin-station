# frozen_string_literal: true

# The pieces shared by the event tickets (shared/_event_ticket, 4C) and the landing's featured tickets
# (shared/_featured_ticket, 4B): link, cover, format line, organizer, state line and the Register button.
module EventTicketHelper # rubocop:disable Metrics/ModuleLength -- the pieces of one ticket
  # A tournament opens at /t/:slug, a league at /leagues/:id.
  def ticket_href(event)
    locale = params[:locale]
    event.is_a?(League) ? league_path(event.slug, locale: locale) : play_event_path(event.slug, locale: locale)
  end

  # The cover as a resized variant, or one of the landing card arts picked from the slug.
  def ticket_banner(event, size: 480)
    if stored_cover?(event) && event.cover.representable?
      rails_representation_path(event.cover.representation(resize_to_limit: [size, size]), only_path: true)
    else
      image_path("landing/c#{(Zlib.crc32(event.slug) % 48) + 1}.jpg")
    end
  end

  # A ticket's cover: the organizer's image, or, without one, the automatic banner (AutoBannerHelper).
  def ticket_cover(event)
    return auto_banner(event) unless stored_cover?(event)

    tag.div(class: "lp-evr-ban", style: "background-image: url('#{ticket_banner(event)}')", "aria-hidden": true)
  end

  # A cover just refused by the form is attached but not stored: it has no versions to show.
  def stored_cover?(event) = event.cover.attached? && event.cover.blob.persisted?

  # "Lisboa · cEDH · pods of four · 5 Swiss rounds · Top 10 · 10,00 €"
  # structure: false on the player's own tickets (/my-events): the rounds and the cut are on the event page.
  # city: false on the event ticket, whose foot shows the city.
  def ticket_line(event, structure: true, city: true)
    safe_join([(ticket_city(event) if city), event_format_label(event), *(ticket_structure(event) if structure),
               ticket_price(event)].compact, " · ")
  end

  # The last part of the address ("Rua Augusta, Lisboa" gives "Lisboa"), or nil; an online league says Online.
  def ticket_city(event)
    return t("leagues.online.place") if event.online?

    event.address.to_s.split(",").last.to_s.strip.presence
  end

  # The swiss rounds and the top cut, when set.
  def ticket_structure(event)
    rounds = event.swiss_rounds_count.to_i
    cut = event.top_cut_size.to_i
    [(t("organizer.shell.swiss_rounds", count: rounds) if rounds.positive?),
     (t("organizer.top_cut_option", size: cut) if cut.positive?)]
  end

  def ticket_price(event)
    return unless event.payment_on_site || event.free? || event.currency

    tag.span(tournament_price(event), class: "whitespace-nowrap")
  end

  # The organizer's picture (their initials without one) and name (a link to the organizer page when the user has
  # a handle), or nil without an organizer.
  def ticket_organizer(event)
    user = event.event_organizer&.user
    return unless user&.name

    tag.p(class: "lp-evr-org") do
      safe_join([ticket_organizer_mark(user), tag.span(ticket_organizer_name(user), class: "lp-evr-on")])
    end
  end

  def ticket_organizer_mark(user)
    if user.avatar.attached?
      return image_tag(url_for(user.avatar.variant(:thumb)), alt: "", width: 18, height: 18,
                                                             data: { organizer_avatar: true })
    end

    tag.i(user.name.split.first(2).pluck(0).join.upcase, "aria-hidden": "true")
  end

  # The organizer's name, linked to /o/:handle when they have one (and organizer pages are on).
  def ticket_organizer_name(user)
    return user.name unless user.handle && Features.on?(:organizers)

    link_to user.name, organizer_profile_path(user.handle, locale: params[:locale])
  end

  # "12 of 48 enrolled" or "12 enrolled".
  def ticket_enrolled(event, enrolled)
    max = event.maximum_participants
    label = max.infinite? ? t("landing.upcoming.enrolled") : t("landing.upcoming.of_max", max: max)
    safe_join([tag.b(enrolled), label])
  end

  # Full while registration is open: the chip reads Sold out and Register becomes Join waiting list. A full event
  # reads Sold out also while its registration waits for its opening time (owner, 2026-12-21: the Nationals, full by
  # invitation, read "Opens 30 Jan, 08:00").
  def ticket_sold_out?(event, sold_out)
    sold_out && event.registration_open? && !event.registration_over?
  end

  # The state as a small outlined tag before the event name ("Sold out", "Registration open", "Swiss round 2");
  # sold out in the warn tone, everything else muted.
  # No tag while registration is simply open where a Register button already says it; open: true (the event ticket,
  # which has no button since 2026-12-13) names it in the open tone. Sold out, closed, running and finished keep theirs.
  # Registration opening later says when ("Opens 20 Mar, 18:00", owner 2026-12-17) wherever it is shown.
  # A finished event says nothing (owner, 2026-12-24: every ticket of a Past list read Finished).
  def ticket_state_line(event, sold_out, open: false)
    return if event.finished?
    return ticket_check_in_line(event) if ticket_check_in_at(event)

    sold = ticket_sold_out?(event, sold_out)
    key = ticket_state_key(event, sold)
    return if key == "registration_open" && !open

    text = sold ? t("play.events.state.sold_out") : event_state_label(event, event.latest_published_round_number)
    tag.span(text, class: "lp-evr-state", data: { state_line: key, tone: ticket_state_tone(event, sold) })
  end

  # The state line's key: sold_out, opens (registration opens later) or the event's state.
  def ticket_state_key(event, sold)
    return "sold_out" if sold
    return "opens" if event.registration_open? && event.registration_waiting?
    return "registration_closed" if event.registration_over?

    event.state
  end

  # Register while a tournament's registration is open; Join waiting list once it is full (when the event keeps
  # one; a full event without a waiting list shows none). A viewer already in the event sees "Registered" (or
  # "On the waiting list") instead, until it is over; one who dropped sees none (the event page says why), and by
  # invitation everyone reads Invitation only (the event page tells who is invited).
  def ticket_register_button(event, sold_out)
    return ticket_viewer_mark(event) if viewer_registrations.key?(event.id)

    return if viewer_drops.include?(event.id) || !event.is_a?(Tournament) || !event.accepts_registrations?
    return ticket_invitation_only if event.invitation_only

    ticket_register_link(event, sold_out)
  end

  def ticket_invitation_only
    tag.span(t("invitations.chip"), class: "text-[12px] font-semibold text-muted", data: { invitation_only: true })
  end

  def ticket_register_link(event, sold_out)
    waitlist = ticket_sold_out?(event, sold_out)
    return if waitlist && !event.waitlist_enabled

    label = waitlist ? t("play.events.join_waitlist") : t("landing.upcoming.register")
    link_to label, ticket_href(event), class: button_classes(:light, size: :xs),
                                       data: { register: true, waitlist: waitlist || nil }
  end

  # The signed-in viewer's own entries: { event_id => waitlisted }, dropped ones left out. One query per page.
  def viewer_registrations
    @viewer_registrations ||= viewer_entries.reject(&:last).to_h { |id, waitlisted, _| [id, waitlisted] }
  end

  # The events the viewer dropped from.
  def viewer_drops = @viewer_drops ||= viewer_entries.select(&:last).to_set(&:first)

  def viewer_entries
    player = current_user&.player
    @viewer_entries ||= player ? EventParticipant.where(player: player).pluck(:event_id, :waitlisted, :dropped) : []
  end

  def ticket_registered(waitlisted)
    label = waitlisted ? t("landing.upcoming.on_waitlist") : t("landing.upcoming.registered")
    tone = waitlisted ? "text-muted" : "text-ok"
    tag.span class: "inline-flex items-center gap-1 text-[12px] font-semibold #{tone}",
             data: { registered: true, waitlisted: waitlisted || nil } do
      safe_join([(icon("check") unless waitlisted), label].compact)
    end
  end
end

# frozen_string_literal: true

# The organizer roster ("desk" view): counters, flat status chips and the drop round.
module RosterHelper
  DESK_CHIP_TONES = {
    # Done (checked in, paid, decklist in): white, like the rest of the interface; only what is missing has colour.
    ok: "text-ink bg-white/[0.08]",
    warn: "text-warn bg-warn/[0.07]",
    bad: "text-danger bg-danger/[0.07]",
    info: "text-info bg-info/[0.07]",
    neutral: "text-muted bg-white/[0.05]",
    # Something settled well (a resolved judge call): green.
    good: "text-ok bg-ok/[0.1]",
    # A label that is not a warning or a count: white, no colour (event state, roles, "Registered").
    plain: "text-ink bg-white/[0.08]",
    # Must be seen at a glance (a table's extra time in the judge center): white on solid red.
    alert: "text-white bg-[#c53030]",
    missing: "text-[#a3adb8] bg-[#a3adb8]/10 border border-dashed border-[#a3adb8]/45"
  }.freeze

  def desk_chip(tone, &block)
    tag.span(class: "inline-flex items-center h-5 px-1.5 rounded text-[12px] font-semibold " \
                    "tracking-[0.02em] whitespace-nowrap #{DESK_CHIP_TONES.fetch(tone)}", &block)
  end

  # A staff member's role, each in its own soft colour (.role-chip, owner 2026-11-29).
  def staff_role_chip(role)
    tag.span t("organizer.staff.roles.#{role}"), class: "role-chip", data: { role: role }
  end

  # One word of the roster's Desk column, coloured by what it says (.desk-word): done green, missing sand,
  # waiting list blue, dropped red; on the invitations page invited orange, registered faint green. No box behind it
  # (owner 2026-11-29).
  def desk_word(tone, text)
    tag.span text, class: "desk-word", data: { tone: tone }
  end

  # The words shown in the Desk column for one participant: attendance, then payment, then the decklist.
  def desk_chips(participant, event)
    chips = [attendance_chip(participant, event), (payment_chip(participant) unless event.free?),
             decklist_chip(participant), fixed_table_chip(participant)]
    tag.span safe_join(chips.compact), class: "inline-flex flex-wrap gap-x-3 gap-y-0.5"
  end

  def fixed_table_chip(participant)
    return unless participant.fixed_table

    desk_word(:done, t("organizer.roster.desk.fixed_table", table: participant.fixed_table))
  end

  def attendance_chip(participant, event)
    return dropped_chip(participant, event) if participant.dropped?
    if participant.waitlisted?
      return desk_word(:waiting, t("organizer.roster.desk.waitlist", position: participant.waitlist_position))
    end

    # Only what is missing (owner, 2026-12-25): a checked-in player says nothing.
    desk_word(:missing, t("organizer.roster.desk.not_checked_in")) unless participant.checked_in?
  end

  def dropped_chip(participant, event)
    round = drop_round(participant, event)
    text = round ? t("organizer.roster.desk.dropped_round", round: round) : t("organizer.roster.desk.dropped")
    desk_word(:dropped, text)
  end

  # The roster's decklist word: a link that opens the decklist in a new tab when it is a web address; commander names
  # typed instead show on hover; "No decklist" when empty.
  def decklist_chip(participant)
    return desk_word(:missing, t("organizer.roster.no_decklist")) if participant.decklist.blank?

    label = t("organizer.roster.decklist")
    return decklist_copy_word(participant, label) if participant.deck_snapshot.present?

    if (url = participant.decklist_url)
      link_to label, url, class: "desk-word underline underline-offset-2", target: "_blank", rel: "noopener noreferrer",
                          data: { tone: "done", decklist_link: true }
    else
      tag.span label, class: "desk-word", title: participant.decklist, data: { tone: "done", decklist_text: true }
    end
  end

  # View decklist in a seat's ⋯ menu (Judge Center, 2026-12-12): the frozen copy in the dialog, else the link in a
  # new tab, else the commander names typed instead (not a link); nothing without a decklist.
  def judge_menu_decklist(participant)
    label = t("organizer.judge_tools.menu.decklist")
    if participant.deck_snapshot.present?
      link_to label, decklist_copy_path(participant), role: "menuitem",
                                                      data: { decklist_copy: true, turbo_frame: "modal" }
    elsif (url = participant.decklist_url)
      link_to label, url, role: "menuitem", target: "_blank", rel: "noopener noreferrer", data: { decklist_link: true }
    elsif participant.decklist.present?
      judge_menu_typed_decklist(label, participant.decklist)
    end
  end

  # Commander names typed instead of a link: shown, not a link.
  def judge_menu_typed_decklist(label, text)
    tag.p(class: "seat-menu-text") { safe_join([tag.span(label), tag.span(text, data: { decklist_text: true })]) }
  end

  def decklist_copy_word(participant, label)
    link_to label, decklist_copy_path(participant), class: "desk-word underline underline-offset-2",
                                                    data: { tone: "done", decklist_copy: true, turbo_frame: "modal" }
  end

  # The staff page of a registration's frozen deck copy (Moxfield decks, 2026-12-09).
  def decklist_copy_path(participant)
    event = participant.event
    if event.is_a?(League)
      organizer_league_decklist_path(event, participant)
    else
      organizer_tournament_decklist_path(event, participant)
    end
  end

  def roster_no_decklist_count(event)
    event.event_participants.count { |p| p.playing? && !p.waitlisted? && p.decklist.blank? }
  end

  def payment_chip(participant)
    return desk_word(:done, t("organizer.roster.desk.paid")) if participant.paid?

    desk_word(:missing, t("organizer.roster.desk.unpaid"))
  end

  # Number of the last round that had started when the player dropped, or nil.
  def drop_round(participant, event)
    return if participant.dropped_at.nil?

    event.rounds.select { |r| r.started_at && r.started_at <= participant.dropped_at }.map(&:number).max
  end

  def roster_unpaid_count(event)
    event.event_participants.count { |p| p.playing? && !p.waitlisted? && !p.paid? }
  end

  # Registration order (1-based) by participant id.
  def registration_order(event)
    event.event_participants.sort_by { |p| [p.created_at, p.id] }.each.with_index(1).to_h { |p, i| [p.id, i] }
  end
end

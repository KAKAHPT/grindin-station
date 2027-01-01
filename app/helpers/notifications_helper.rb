# frozen_string_literal: true

module NotificationsHelper # rubocop:disable Metrics/ModuleLength
  include RoadHelper # the Road group's tile draws road_logo

  EURO_NOTICE_PAGES = [[/\Aeuro_(event|tickets)_/, :eurostaff_events_path],
                       [/\Aeuro_article_/, :eurostaff_articles_path],
                       [/\Aeuro_(pool|share)_set\z/, :eurostaff_tickets_path],
                       [/\Aeuro_(ticket|change)_/, :eurostaff_qualified_path]].freeze

  POPOVER_LIMIT = 8
  WORD_ASSOCIATIONS = %i[user team pod circuit].freeze

  # The bell pop-up's rows (notifications/_popover_body): the newest unread ones and how many more there are. Drawn
  # with every page (notifications/_bell) and by NotificationsController. unread: the count when already known.
  # Nothing unread costs no query; the rows' subjects come with what their lines name (notification_words), each kind
  # of subject with the associations it has, so the rows never ask one by one.
  def notifications_popover_locals(user, unread = nil)
    scope = user.notifications.unread
    unread ||= scope.count
    return { notifications: [], more: 0 } if unread.zero?

    rows = scope.preload(subject: :event).order(created_at: :desc).limit(POPOVER_LIMIT).to_a
    preload_notification_words(rows)
    { notifications: rows, more: [unread - POPOVER_LIMIT, 0].max }
  end

  def preload_notification_words(rows)
    subjects = rows.filter_map(&:subject)
    subjects.group_by(&:class).each do |klass, list|
      names = WORD_ASSOCIATIONS.select { |name| klass.reflect_on_association(name) }
      ActiveRecord::Associations::Preloader.new(records: list, associations: names).call if names.any?
    end
    preload_road_words(subjects)
    preload_words_of(subjects.grep(EventInvitation), event: :final_circuit)
    preload_organizer_words(rows)
  end

  # The notices naming the event's organizers: an organizer's name falls back to the person's.
  def preload_organizer_words(rows)
    named = { event_organizer: :user }
    collabs, others = rows.partition { |row| row.subject.is_a?(EventCollaboration) }
    preload_words_of(collabs.map(&:subject), [named, { event: named }])
    preload_words_of(others.map(&:subject).grep(CommunityMessage), named)
    preload_words_of(others.select { |row| row.kind == Follows::NewEvent::OPENED }.filter_map(&:subject), named)
  end

  # A Road notice names the qualifier's holders and the players passed over: both come with the rows.
  def preload_road_words(subjects)
    qualifiers = subjects.select { |subject| subject.is_a?(Event) && subject.road_ticket_count }
    preload_words_of(qualifiers, road_tickets: { event_participant: { player: :user } })
    passed = qualifiers.select { |event| event.road_passed_over_ids.any? }
    preload_words_of(passed, event_participants: { player: :user })
  end

  def preload_words_of(records, associations)
    ActiveRecord::Associations::Preloader.new(records: records, associations: associations).call if records.any?
  end

  STAFF_LEAGUE_KINDS = %w[league_cancel_requested league_table_stale league_correction_requested].freeze
  EVENT_PAGE_KINDS = %w[registered waitlisted waitlist_promoted waitlist_invited event_message
                        saved_few_seats saved_date_announced featured_approved featured_declined].freeze

  # Each kind's group, shown as a coloured symbol before the notice (2026-12-05).
  NOTIFICATION_GROUPS = {
    "round" => %w[round_published league_table_full],
    "ticket" => %w[registered waitlist_promoted decklist_public featured_requested featured_approved
                   featured_declined invitation_declined event_canceled event_restored event_closed
                   event_reopened],
    "wait" => %w[waitlisted waitlist_invited],
    "judge" => %w[judge_call table_contested result_contested head_judge_asked league_suspended
                  league_suspension_lifted],
    "result" => %w[table_result_missing league_result_reported league_confirm_result league_correction_requested
                   league_correction_done league_correction_kept],
    "clock" => %w[league_table_stale league_cancel_requested league_cancel_approved league_cancel_refused],
    "mention" => %w[mentioned],
    "message" => %w[event_message community_message followed_event followed_event_together],
    "staff" => %w[staff_message staff_added event_collab_invited event_collab_accepted event_collab_declined
                  event_collab_removed event_collab_left event_corrected],
    "organizer" => %w[organizer_approved],
    "team" => %w[team_requested team_invited team_accepted],
    "circuit" => %w[circuit_request_received circuit_request_approved circuit_request_declined],
    "badge" => %w[judge_approved judge_declined judge_revoked judge_staff_revoked judge_application_received
                  judge_application_accepted judge_application_declined],
    "saved" => %w[saved_few_seats saved_date_announced saved_circuit_event],
    "euro" => %w[euro_role_given euro_role_removed euro_event_waiting euro_event_accepted euro_event_sent_back
                 euro_event_declined euro_event_lowered euro_pool_set euro_share_set euro_tickets_asked
                 euro_tickets_granted euro_tickets_declined euro_ticket_to_approve euro_ticket_approved
                 euro_ticket_sent_back euro_ticket_paid euro_ticket_unpaid euro_change_waiting euro_change_sent_back
                 euro_change_accepted euro_change_declined euro_article_waiting euro_article_approved
                 euro_article_sent_back],
    "stream" => %w[stream_kit_asked stream_kit_given stream_kit_declined stream_kit_report],
    "road" => %w[road_tickets_due road_tickets_by_hand road_tickets_auto_given],
    "site" => %w[announcement api_asked api_given api_declined api_taken]
  }.flat_map { |group, kinds| kinds.map { |kind| [kind, group] } }.to_h.freeze

  # One stroked path per group (24×24); "other" for a kind without a group.
  NOTIFICATION_ICON_PATHS = {
    "round" => "M4 4l10.5 10.5M12.5 16.5l4-4M15 15l4.5 4.5M20 4 9.5 14.5M7.5 12.5l4 4M9 15l-4.5 4.5",
    "ticket" => "M4 7h16v3a2 2 0 0 0 0 4v3H4v-3a2 2 0 0 0 0-4zM9 12l2 2 4-4",
    "wait" => "M6 3h12M6 21h12M7.5 3c0 5 4.5 6 4.5 9s-4.5 4-4.5 9M16.5 3c0 5-4.5 6-4.5 9s4.5 4 4.5 9",
    "judge" => "M12 3.5l9 16H3zM12 10v4.2M12 17.1v.1",
    "result" => "M9 3.5h6v3H9zM7 5H5v15.5h14V5h-2M8.8 13.2l2.2 2.2 4.2-4.4",
    "clock" => "M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17zM12 7.5V12l3 2",
    "mention" => "M12 8.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7zM15.5 12v1.5a2.5 2.5 0 0 0 5 0V12a8.5 8.5 0 1 0-3.3 " \
                 "6.7",
    "message" => "M4 10v4h3l8 4.5v-13L7 10zM18 9.5a4 4 0 0 1 0 5M8.5 14.5 10 20h2.5",
    "staff" => "M4 5.5h16v10H10l-4.5 3.5v-3.5H4zM8 9.5h8M8 12.5h5",
    "team" => "M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zM2.5 20c0-3.6 2.9-6 6.5-6s6.5 2.4 6.5 6M16 4.3a3.5 3.5 " \
              "0 0 1 0 6.4M18 14.4c2 .6 3.5 2.6 3.5 5.6",
    "circuit" => "M3 10h4v4H3zM17 4h4v4h-4zM17 16h4v4h-4zM7 12h5M12 6v12M12 6h5M12 18h5",
    "badge" => "M14 4l6 6M10 8l6 6M12 6l-8 8 4 4 8-8M3 21h9",
    "organizer" => "M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17zM8 12.3l2.8 2.8 5.2-5.6",
    "saved" => "M7 3.5h10a1 1 0 0 1 1 1v16l-6-4-6 4v-16a1 1 0 0 1 1-1z",
    "euro" => "M12 3.5l1.2 2.5 2.7.4-2 1.9.5 2.7-2.4-1.3-2.4 1.3.5-2.7-2-1.9 2.7-.4zM4.5 13.5l.6 1.3 1.4.2-1 1 .2 " \
              "1.4-1.2-.7M19.5 13.5l-.6 1.3-1.4.2 1 1-.2 1.4 1.2-.7M9 19.5h6",
    "stream" => "M4 6.5h11v11H4zM15 10.5l5-3v9l-5-3",
    "other" => "M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.94 1.94 0 0 0 3.4 0"
  }.freeze

  NOTIFICATION_SVG = { viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": 1.7,
                       "stroke-linecap": "round", "stroke-linejoin": "round" }.freeze

  # The coloured symbol before a notice: a small tile in its group's colour (CSS .notif-ic-<group>).
  # The Road group's tile holds the championship's logo instead of a drawn symbol, the site's own notices its mark.
  def notification_icon(notification)
    group = NOTIFICATION_GROUPS.fetch(notification.kind, "other")
    svg =
      if group == "road" then road_logo(18)
      elsif group == "site" then render("shared/mark")
      else tag.svg(tag.path(d: NOTIFICATION_ICON_PATHS.fetch(group)), **NOTIFICATION_SVG)
      end
    tag.span(svg, class: ["notif-ic", "notif-ic-#{group}"], data: { notification_icon: group }, "aria-hidden": "true")
  end

  # Notices with words of their own for when what they are about is gone.
  GONE = %w[judge_staff_revoked staff_added stream_kit_asked api_asked judge_application_received
            judge_application_accepted table_result_missing].freeze

  # The line for one notification, linked to where it is dealt with when there is such a page.
  def notification_line(notification)
    subject = notification.subject
    if subject.nil? && GONE.include?(notification.kind)
      return t("notifications.#{notification.kind}_gone")
    end

    text = notification_text(notification)
    path = notification_target(notification)
    path ? link_to(text, path, class: "hover:text-accent hover:underline") : text
  end

  # A notice's sentence, as the bell writes it.
  def notification_text(notification)
    event = notification_event(notification)
    t(notification_key(notification),
      default: notification.kind.humanize,
      **notification_words(notification.subject, event),
      **road_notification_words(notification),
      **organizer_words(notification, event),
      euro_role: notification.subject.try(:label),
      until: kit_end(notification),
      article: (notification.subject.title if notification.subject.is_a?(::Euro::Article)))
  end

  # Grindin's pick with none of its tickets still held (every player passed over, or the organizer changed them)
  # reads without a list of names.
  def notification_key(notification)
    if notification.kind == "road_tickets_auto_given" && notification.subject.is_a?(Event) &&
       road_holders(notification.subject).empty?
      return "notifications.road_auto_given_none"
    end
    return "notifications.saved_circuit_event_left" if circuit_left?(notification)
    return "notifications.stream_kit_given_until" if notification.kind == "stream_kit_given" && kit_end(notification)

    "notifications.kinds.#{notification.kind}"
  end

  # An event that came into a saved circuit and has left it since, for another one or none: the notice names no
  # circuit, only one its reader saved. A page lists one person's notices, so their circuits are read once.
  def circuit_left?(notification)
    return false unless notification.kind == Circuits::NewEvent::KIND && notification.subject

    saved_circuit_ids(notification.user_id).exclude?(notification.subject.circuit_id)
  end

  def saved_circuit_ids(user_id)
    @saved_circuit_ids ||= SavedCircuit.where(user_id: user_id).pluck(:circuit_id)
  end

  # Where a notice is dealt with, or nil.
  def notification_target(notification)
    notification_path_for(notification, notification_event(notification))
  end

  def notification_event(notification)
    subject = notification.subject
    subject.is_a?(Event) ? subject : subject.try(:event)
  end

  private

  # What the texts may name: the event, the user or team behind the subject, and the round that was published; the
  # deploy-day decklist notice (decklist_public) also asks a registration with a link but no copy to confirm.
  def notification_words(subject, event) # rubocop:disable Metrics/AbcSize -- one word per kind
    { event: event&.name, name: subject.try(:user).try(:display_name), team: subject.try(:team).try(:name),
      round: (subject.display_name if subject.is_a?(Round)), circuit: subject.try(:circuit).try(:name),
      position: subject.try(:waitlist_position), table: notification_table(subject).try(:number),
      message: (subject.body if [EventMessage, Announcement, CommunityMessage].include?(subject.class)),
      org: organization_word(subject),
      role: (t("organizer.staff.roles.#{subject.role}") if subject.is_a?(EventStaff)),
      confirm: (subject.try(:deck_unconfirmed?) ? " #{t('notifications.decklist_confirm')}" : "") }
  end

  # The organizer a notice is about, or who wrote it.
  def organization_word(subject)
    organizer = subject.is_a?(CommunityMessage) ? subject.event_organizer : subject
    organizer.name if organizer.is_a?(EventOrganizer)
  end

  def notification_table(subject) = subject.is_a?(Pod) ? subject : subject.try(:pod)

  # Organizing together: the host's and the invited organization's names.
  def collab_words(subject, event)
    return {} unless subject.is_a?(EventCollaboration)

    { host: event&.event_organizer&.name, org: subject.event_organizer.name }
  end

  # The event's organizer, and the organization a collaboration is with.
  def organizer_words(notification, event)
    return collab_words(notification.subject, event) unless notification.kind == Follows::NewEvent::OPENED

    { host: event&.event_organizer&.name }
  end

  # A Road notice's words: the tickets, the deadline, and for Grindin's pick the holders and who was passed over.
  def road_notification_words(notification)
    event = notification.subject
    return {} unless notification.kind.start_with?("road_") && event.is_a?(Event)

    words = { count: event.road_ticket_count.to_i,
              due: event.road_due_at && l(event.road_due_at.to_date, format: "%-d %b") }
    return words unless notification.kind == "road_tickets_auto_given"

    words.merge(holders: road_placed_names(road_holders(event)), passed: road_passed_words(event))
  end

  # The tickets Grindin gave that are still held as it gave them (given_by nil); the organizer's own picks are theirs.
  def road_holders(event)
    tickets = event.road_tickets
    tickets = tickets.includes(event_participant: { player: :user }) unless tickets.loaded?
    tickets.select { |ticket| ticket.given_by_id.nil? }.map(&:event_participant)
  end

  # Grindin's pick: the players passed over because they already held a ticket, in the pick's order.
  def road_passed_words(event)
    ids = event.road_passed_over_ids
    return "" if ids.empty?

    entries = event.event_participants
    entries = entries.includes(player: :user) unless entries.loaded?
    by_id = entries.index_by(&:id)
    passed = ids.filter_map { |id| by_id[id] }
    passed.empty? ? "" : t("notifications.road_passed", names: road_names(passed), count: passed.size)
  end

  def road_names(entries) = entries.map { |entry| entry.player.name }.to_sentence

  # "Ana Lopes (2nd) and Marta Reis (3rd)".
  def road_placed_names(entries)
    entries.map do |entry|
      entry.final_position ? "#{entry.player.name} (#{my_ordinal(entry.final_position)})" : entry.player.name
    end.to_sentence
  end

  # Judge call → the staff's Judge Center; contested result or published round → the player's table; mention → the
  # feed; team request, invitation or acceptance → the account's Team card; registration or waiting list → the event
  # page.
  def notification_path_for(notification, event) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/AbcSize, Metrics/MethodLength -- one line per kind
    locale = params[:locale]
    case notification.kind
    when "mentioned" then mention_path(locale)
    when "organizer_approved" then organizer_root_path(locale: locale)
    when "announcement" then notification.subject&.link
    when "community_message" then organizer_page_path(notification.subject&.event_organizer, locale)
    when "decklist_public" then account_path(locale: locale, section: "visibility")
    when /\Ateam_/ then account_path(locale: locale, section: "team")
    when /\Aleague_/ then league_notification_path(notification.kind, event, locale)
    when /\Acircuit_request_/ then circuit_request_notification_path(notification, event, locale)
    when "judge_call", "table_contested", "head_judge_asked", "staff_message"
      event && judge_call_path_for(event, locale)
    when "event_restored", Circuits::NewEvent::KIND, *Follows::NewEvent::KINDS
      event && admin_notice_path(event, locale, public: true)
    when "event_corrected", "event_closed", "event_reopened" then event && admin_notice_path(event, locale)
    when "staff_added" then event && staff_desk_path(event, locale)
    when /\Ajudge_application_/ then event && judge_application_path_for(notification.kind, event, locale)
    when /\Aevent_collab_/ then event && collab_notification_path(notification.kind, event, locale)
    when "judge_approved", "judge_declined", "judge_revoked", "judge_staff_revoked"
      judge_badge_notification_path(notification.kind, event, locale)
    when "result_contested", "round_published", "table_result_missing"
      (own_table_path(event, locale) if page_there?(event))
    when /\Aeuro_/ then euro_notification_path(notification.kind, locale)
    when /\Aroad_/ then road_notification_path(event, locale)
    when /\Astream_kit_/ then stream_kit_notification_path(notification.kind, locale)
    when /\Aapi_/ then api_notification_path(notification.kind, locale)
    when "featured_requested" then admin_events_path(featured: "requested", locale: locale)
    when "invitation_declined" then invitation_declined_path(event, locale, notification.user_id)
    when *EVENT_PAGE_KINDS then (event_page_path(event, locale) if page_there?(event))
    end
  end

  # What a site admin did to an event (Events::Control, a correction) → for its organizer the event in Organizer mode,
  # for whoever hears it is back (or that a followed organizer opened it) its public page; nothing while that page does
  # not exist.
  def admin_notice_path(event, locale, public: false)
    return if event.is_a?(League) && !Features.on?(:leagues)
    return staff_desk_path(event, locale) unless public

    event_page_path(event, locale) unless event.hidden_from_public?
  end

  # Put on the Staff → the event's page in Organizer mode, which every role opens.
  def staff_desk_path(event, locale)
    return organizer_league_path(event, locale: locale) if event.is_a?(League)

    organizer_tournament_path(event, locale: locale)
  end

  # Organizing together: an invitation, or the host removing them → the organization's Organize together page; an
  # answer or the organization leaving → the event's Staff, where the host sees the list.
  def collab_notification_path(kind, event, locale)
    return organizer_collaborations_path(locale: locale) if kind.in?(%w[event_collab_invited event_collab_removed])
    return organizer_league_path(event, tab: "staff", locale: locale) if event.is_a?(League)

    organizer_tournament_staff_index_path(event, locale: locale)
  end

  # An application → the event's Staff, where it is answered; accepted → the event in Organizer mode; declined → its
  # public page.
  def judge_application_path_for(kind, event, locale)
    return staff_desk_path(event, locale) if kind == "judge_application_accepted"
    return (event_page_path(event, locale) if page_there?(event)) if kind == "judge_application_declined"
    return organizer_league_path(event, tab: "staff", locale: locale) if event.is_a?(League)

    organizer_tournament_staff_index_path(event, locale: locale)
  end

  # A Road notice opens the qualifier's holders card, while the module is on.
  def road_notification_path(event, locale)
    event && Features.on?(:road) && edit_organizer_tournament_path(event, anchor: "road-tickets", locale: locale)
  end

  # The championship's notices open the Eurostaff page where each is dealt with (nothing for a role taken away);
  # the player's own notice opens the public list of qualified players.
  def euro_notification_path(kind, locale)
    return if kind == "euro_role_removed" || !Features.on?(:euro)
    return euro_path(tab: "qualified", locale: locale) if kind == "euro_ticket_approved"

    page = EURO_NOTICE_PAGES.find { |pattern, _page| pattern.match?(kind) }&.last || :eurostaff_root_path
    public_send(page, locale: locale)
  end

  # The last day of a Stream Kit that has one.
  def kit_end(notification)
    kit = notification.subject
    l(kit.ends_on, format: "%-d %b %Y") if kit.is_a?(StreamKit::Kit) && kit.ends_on
  end

  # The organizer's public page while there are such pages and theirs opens, else the notices.
  def organizer_page_path(organizer, locale)
    return notifications_path(locale: locale) unless Features.on?(:organizers) && organizer&.reachable?

    organizer_profile_path(organizer.user.handle, locale: locale)
  end

  # A request for a key → Admin → API; the answer → its page in Organizer mode.
  def api_notification_path(kind, locale)
    return unless Features.on?(:api)

    kind == "api_asked" ? admin_api_keys_path(locale: locale) : organizer_api_path(locale: locale)
  end

  # A request or a problem sent from a dock → Admin → Stream Kit; the answer → its page in Organizer mode.
  def stream_kit_notification_path(kind, locale)
    return unless Features.on?(:stream_kit)

    return admin_stream_kits_path(locale: locale) if %w[stream_kit_asked stream_kit_report].include?(kind)

    organizer_stream_kit_path(locale: locale)
  end

  # Judge badge notices → the account's Judge card; a revoked judge on an organizer's staff → that event's Staff tab.
  def judge_badge_notification_path(kind, event, locale)
    return account_path(locale: locale, section: "judge") unless kind == "judge_staff_revoked"
    return nil if event.nil?
    return organizer_league_path(event, tab: "staff", locale: locale) if event.is_a?(League)

    organizer_tournament_staff_index_path(event, locale: locale)
  end

  # "I can't go": a circuit's final opens its Final section (where the seat passed on) for the circuit's owner; any
  # other event, and a co-organizer of the final (who cannot open the circuit), its Invitations.
  def invitation_declined_path(event, locale, user_id)
    return if event.nil?

    circuit = event.final_circuit if Features.on?(:circuits)
    if circuit && circuit.event_organizer&.user_id == user_id
      return organizer_circuit_path(circuit, tab: "final", anchor: "circuit-final", locale: locale)
    end

    organizer_tournament_invitations_path(event, locale: locale)
  end

  # Whether players can open the event's pages: not a draft nor a canceled one, nor a league while leagues are off.
  def page_there?(event)
    return false if event.nil? || event.state.in?(Event::HIDDEN_STATES)

    !event.is_a?(League) || Features.on?(:leagues)
  end

  # The player's table: My table in a tournament, My round on a league's page.
  def own_table_path(event, locale)
    return league_path(event.slug, tab: "mine", locale: locale) if event.is_a?(League)

    play_me_path(event.slug, locale: locale)
  end

  # A tournament's public page, or the league's page.
  def event_page_path(event, locale)
    event.is_a?(League) ? league_path(event.slug, locale: locale) : play_event_path(event.slug, locale: locale)
  end

  # A request received → the circuit's organizer page (its Requests card); a decision → the event's organizer page.
  def circuit_request_notification_path(notification, event, locale)
    return unless Features.on?(:circuits)
    if notification.kind == "circuit_request_received"
      return organizer_circuit_path(notification.subject.circuit_id, tab: "requests", locale: locale)
    end
    return unless event

    return organizer_league_path(event, locale: locale) if event.is_a?(League)

    organizer_tournament_path(event, locale: locale)
  end

  # A league's contested result goes to the organizer's league page; a tournament's to its Judge Center.
  def judge_call_path_for(event, locale)
    return organizer_tournament_judge_calls_path(event, locale: locale) unless event.is_a?(League)

    judge_center_path_for(event, locale: locale) if Features.on?(:leagues)
  end

  # Staff notices (a cancellation asked, a table stuck) lead to the organizer's league page; the players'
  # (table full, cancellation decided) to the league's Tables tab.
  def league_notification_path(kind, league, locale)
    return unless league && Features.on?(:leagues)

    return organizer_league_path(league, locale: locale) if kind.in?(STAFF_LEAGUE_KINDS)
    return unless page_there?(league)

    tab =
      if kind.start_with?("league_correction", "league_result") then "played"
      elsif kind.start_with?("league_suspen") then "tables"
      else "mine"
      end
    league_path(league.slug, tab: tab, locale: locale)
  end

  # The feed, or nothing while it is paused (config/features.yml).
  def mention_path(locale) = (feed_path(locale: locale) if Features.on?(:feed))
end

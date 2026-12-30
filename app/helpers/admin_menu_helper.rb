# frozen_string_literal: true

# The admin pages in their groups, with what waits beside each (2026-12-16): the side menu
# (admin/_sidebar), the tabs and the phone menu (admin/_nav).
module AdminMenuHelper
  # Which waiting kinds each page answers (the Overview's rows): their count shows beside it.
  ADMIN_MENU_WAITING = { organizers: :organizers, judges: :judges, events: :featured, feed: :posts, euro: :euro,
                         stream_kit: %i[stream_kit stream_kit_requests], api: :api_requests }.freeze

  # [[group, [page, …]], …], the first group (Overview) without a name. A page is
  # { key:, label:, path:, icon:, active:, badge:, badge_kind: }; badge is what waits there (nil when nothing),
  # badge_kind what it counts: the Overview's waiting kinds, :total, :errors.
  def admin_menu
    @admin_menu ||=
      admin_menu_groups.map do |group, pages|
        [group, pages.compact.map { |key, path, icon| admin_menu_page(key, path, icon) }]
      end
  end

  # What waits for the admin (the Overview's own Admin::Waiting when it has one), once per request.
  def admin_waiting
    @admin_waiting ||= overview_waiting || Admin::Waiting.new(user: Current.user)
  end

  private

  # The Overview's controller already built the board (@waiting): the menu asks nothing twice.
  def overview_waiting
    waiting = @waiting # rubocop:disable Rails/HelperInstanceVariable
    waiting if waiting.is_a?(Admin::Waiting)
  end

  def admin_menu_groups # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one line per page
    [[nil, [[:overview, admin_root_path, "house"]]],
     [:requests, [[:organizers, admin_organizers_path, "briefcase"], [:judges, admin_judges_path, "gavel"]]],
     [:site, [[:events, admin_events_path, "calendar"], [:accounts, admin_accounts_path, "user-list"],
              [:formats, admin_formats_path, "cards"],
              [:announcements, admin_announcements_path, "megaphone"],
              ([:circuits, admin_circuits_path, "tree-structure"] if Features.on?(:circuits)),
              ([:feed, admin_feed_path, "newspaper"] if Features.on?(:feed)),
              ([:invitational, admin_invitational_path, "ranking"] if Features.on?(:rankings)),
              ([:euro, admin_euro_root_path, "trophy"] if Features.on?(:euro)),
              ([:stream_kit, admin_stream_kits_path, "broadcast"] if Features.on?(:stream_kit)),
              ([:api, admin_api_keys_path, "globe"] if Features.on?(:api))]],
     [:system, [[:audit, admin_audit_path, "shield-check"], [:errors, admin_errors_path, "x-circle"],
                [:modules, admin_modules_path, "gear"]]]]
  end

  def admin_menu_page(key, path, icon)
    count, kind = admin_menu_badge(key)
    { key: key, label: t("admin.nav.#{key}"), path: path, icon: icon, active: admin_tab == key,
      badge: (count if count.positive?), badge_kind: (kind if count.positive?) }
  end

  def admin_menu_badge(key)
    case key
    when :overview then [admin_waiting.total, :total]
    when :errors then [ErrorEvent.unresolved.distinct.count(:fingerprint), :errors]
    else
      kinds = Array(ADMIN_MENU_WAITING[key])
      [admin_waiting.rows.select { |row| kinds.include?(row.kind) }.sum(&:number), kinds.first]
    end
  end
end

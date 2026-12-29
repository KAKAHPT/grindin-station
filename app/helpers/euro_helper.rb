# frozen_string_literal: true

# cEDH European Championship: words shared by the public page, Eurostaff and Admin Euro.
module EuroHelper
  # A news article's state word: published green, waiting for approval amber, a draft plain.
  def euro_article_tone(article) = { "published" => "ok", "pending" => "wait" }.fetch(article.state, "off")

  # "3–4 Jun 2028", "3 Jun 2028", or nil while the dates are not set.
  def euro_dates(championship)
    first = championship.starts_on
    last = championship.ends_on || first
    return unless first
    return euro_day(first) if last == first
    return "#{first.day}–#{euro_day(last)}" if [first.month, first.year] == [last.month, last.year]

    "#{euro_day(first)} – #{euro_day(last)}"
  end

  def euro_day(date) = l(date, format: "%-d %b %Y")

  # "Palazzo dei Congressi, Roma, Italy", from what is filled in; nil when nothing is.
  def euro_place(championship)
    country = (country_name(championship.country) if championship.country.present?)
    [championship.venue, championship.city, country].compact_blank.join(", ").presence
  end

  # A state as a plain coloured word (never a pill): On in green, Off in red.
  def euro_on_word(on)
    tag.span t(on ? "admin.modules.state_on" : "admin.modules.state_off"), class: "eu-state",
                                                                           data: { tone: on ? "ok" : "no" }
  end

  def eurostaff_mode? = controller_path.start_with?("eurostaff/")
  def admin_euro_mode? = controller_path.start_with?("admin/euro/")

  # The viewer's menu shows Eurostaff to the championship's staff and to site admins, while the module is on.
  def euro_staff_viewer?
    return false unless Features.on?(:euro) && current_user

    current_user.admin? || Euro::Role.for(current_user).any?
  end

  # The address of a stored picture of the championship in one of its sizes; nil without one, and for a picture
  # just refused by a failed save (not stored, so it has no address).
  def euro_picture_url(attachment, variant)
    return unless attachment&.attached? && attachment.blob.persisted? && !attachment.blob.changed?

    euro_css_url(url_for(attachment.variant(variant)))
  end

  # A picture's address, safe inside a style's url('…'): a file's name may carry a quote or a bracket.
  def euro_css_url(url) = url.to_s.gsub(/['()]/) { |char| format("%%%02X", char.ord) }

  # The championship's logo as a menu mark; the trophy until one is uploaded.
  def euro_menu_mark
    logo = euro_picture_url(Euro::Championship.first&.logo, :thumb)
    return icon("trophy", class: "w-[18px] h-[18px]") unless logo

    image_tag logo, alt: "", width: 18, height: 18, class: "size-[18px] object-contain"
  end

  # One figure tile of Eurostaff and Admin Euro: a small label over a large number, an optional note under it.
  def euro_figure(label, value, note = nil, name: nil)
    tag.div(class: "eu-fig", data: { euro_figure: name }) do
      safe_join([tag.small(label), tag.b(safe_join([value, (tag.i(note) if note)].compact))])
    end
  end

  # The OpenStreetMap embed of the Final's venue; nil until both coordinates are set.
  def euro_map_url(championship)
    lat = championship.latitude&.to_f
    lon = championship.longitude&.to_f
    return unless lat && lon

    box = [lon - 0.012, lat - 0.006, lon + 0.012, lat + 0.006].map { |n| n.round(5) }.join(",")
    "https://www.openstreetmap.org/export/embed.html?#{{ bbox: box, layer: 'mapnik',
                                                         marker: "#{lat},#{lon}" }.to_query}"
  end

  # The same place on OpenStreetMap's own site, for a link under the map.
  def euro_map_link(championship)
    lat = championship.latitude.to_f
    lon = championship.longitude.to_f
    "https://www.openstreetmap.org/?mlat=#{lat}&mlon=#{lon}#map=16/#{lat}/#{lon}"
  end

  # The schedule's days as [date, title, lines]; a day whose date cannot be read is left out.
  def euro_schedule_days(championship)
    championship.schedule.filter_map do |day|
      date = Date.iso8601(day["day"].to_s)
      [date, day["title"], Array(day["lines"])]
    rescue Date::Error
      nil
    end
  end

  # A typed text as paragraphs (a blank line starts a new one).
  def euro_paragraphs(text) = text.to_s.split(/(?:\r?\n){2,}/).map(&:strip).compact_blank

  # Where each photo of past editions sits behind the public page: left %, top %, width %, tilt.
  EURO_FRAMES = [[-3, 6, 30, -7], [30, -4, 26, 4], [66, 4, 34, -3], [8, 40, 28, 5], [40, 34, 30, -5],
                 [74, 44, 28, 6], [-4, 72, 32, 3], [32, 70, 28, -4], [64, 76, 32, -6]].freeze

  def euro_frame_style(index, url)
    left, top, width, tilt = EURO_FRAMES[index % EURO_FRAMES.size]
    "left:#{left}%;top:#{top}%;width:#{width}%;--r:#{tilt}deg;background-image:url('#{euro_css_url(url)}')"
  end

  EURO_TAB_ICONS = { "overview" => "house", "about" => "info", "qualified" => "trophy", "organizers" => "users-three",
                     "metagame" => "cards", "news" => "newspaper" }.freeze

  # The public page's tabs for the phones' drawer: each { label:, path:, active:, icon:, badge:, badge_class: }.
  def euro_public_tabs(open, counts)
    Euro::PagesController::TABS.map do |name|
      { label: t("euro.tabs.#{name}"), path: euro_path(tab: (name unless name == "overview")), active: name == open,
        icon: EURO_TAB_ICONS[name], badge: counts[name].to_i.positive? ? counts[name] : nil, badge_class: "eu-count" }
    end
  end

  # Eurostaff's sections for this viewer (side menu and the phones' drawer): each { label:, path:, active:, icon: },
  # rule: true = a line above it.
  def eurostaff_sections(access)
    eurostaff_work_sections + eurostaff_own_sections(access)
  end

  # The sections only some of the staff have: Articles, Public page, Team, Admin Euro.
  def eurostaff_own_sections(access)
    [(eurostaff_section("articles", eurostaff_articles_path, "megaphone") if access.can?(:write_news)),
     (eurostaff_section("page", eurostaff_page_path, "pencil") if access.can?(:edit_page)),
     *(eurostaff_people_sections if access.final? || access.country_to?),
     (eurostaff_admin_section if access.site_admin?)].compact
  end

  # The sections every member of the staff has; Events carries how many requests wait for this person.
  def eurostaff_work_sections
    [eurostaff_section("overview", eurostaff_root_path, "house"),
     eurostaff_section("events", eurostaff_events_path, "calendar-blank", count: waiting.count(:events)),
     eurostaff_section("tickets", eurostaff_tickets_path, "cards"),
     eurostaff_section("qualified", eurostaff_qualified_path, "trophy", count: waiting.count(:qualified))]
  end

  def eurostaff_admin_section
    { label: t("topbar.admin_euro"), path: admin_euro_root_path, active: false, icon: "shield-check", rule: true }
  end

  def eurostaff_section(name, path, icon, count: 0)
    { label: t("eurostaff.nav.#{name}"), path: path, active: controller_path == "eurostaff/#{name}", icon: icon,
      badge: (count if count.positive?), badge_class: "eu-count" }
  end
end

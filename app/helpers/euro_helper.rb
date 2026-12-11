# frozen_string_literal: true

# cEDH European Championship: words shared by the public page, Eurostaff and Admin Euro.
module EuroHelper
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

    current_user.admin? || Euro::Role.active.exists?(user_id: current_user.id)
  end

  # The address of a stored picture of the championship in one of its sizes; nil without one, and for a picture
  # just refused by a failed save (not stored, so it has no address).
  def euro_picture_url(attachment, variant)
    return unless attachment&.attached? && attachment.blob.persisted? && !attachment.blob.changed?

    url_for(attachment.variant(variant))
  end

  # The championship's logo as a menu mark; the trophy until one is uploaded.
  def euro_menu_mark
    logo = euro_picture_url(Euro::Championship.first&.logo, :thumb)
    return icon("trophy", class: "w-[18px] h-[18px]") unless logo

    image_tag logo, alt: "", width: 18, height: 18, class: "size-[18px] object-contain"
  end

  # One figure tile of Eurostaff and Admin Euro: a small label over a large number, an optional note under it.
  def euro_figure(label, value, note = nil)
    tag.div(class: "eu-fig") do
      safe_join([tag.small(label), tag.b(safe_join([value, (tag.i(note) if note)].compact))])
    end
  end

  # Eurostaff's sections for this viewer (side menu and the phones' drawer): each { label:, path:, active:, icon: },
  # rule: true = a line above it.
  def eurostaff_sections(access)
    sections = [eurostaff_section("overview", eurostaff_root_path, "house")]
    sections << eurostaff_section("page", eurostaff_page_path, "pencil-simple") if access.can?(:edit_page)
    sections << eurostaff_section("team", eurostaff_team_path, "users-three") if access.final? || access.country_to?
    if access.site_admin?
      sections << { label: t("topbar.admin_euro"), path: admin_euro_root_path, active: false, icon: "shield-check",
                    rule: true }
    end
    sections
  end

  def eurostaff_section(name, path, icon)
    { label: t("eurostaff.nav.#{name}"), path: path, active: controller_path == "eurostaff/#{name}", icon: icon }
  end
end

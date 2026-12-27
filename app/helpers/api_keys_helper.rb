# frozen_string_literal: true

# The keys of the API, on Admin → API and on Organizer mode → API.
module ApiKeysHelper
  # "shop.example/events", without the https.
  def api_key_site(site) = site.to_s.sub(%r{\Ahttps?://}, "").delete_suffix("/")

  def api_key_last_use(day)
    return t("api_keys.never") if day.nil?

    day == Time.zone.today ? t("api_keys.today") : l(day, format: "%-d %b %Y")
  end

  def api_key_end(key)
    return t("api_keys.admin.no_end") if key.ends_on.nil?

    date = l(key.ends_on, format: "%-d %b %Y")
    key.ended? ? t("api_keys.admin.ended", date: date) : date
  end

  # Whose it is: an organizer's (or still to be made by them), or one made on Admin → API.
  def api_key_origin(key)
    return t("api_keys.admin.made_here") if key.event_organizer.nil?

    t(key.made? ? "api_keys.admin.of_organizer" : "api_keys.admin.not_made")
  end

  # What Organizer mode → API shows about the key; the first that fits.
  def api_key_state(key, request)
    if key&.usable? then key.made? ? :key : :given
    elsif request.waiting? then :waiting
    elsif request.allowed_on then :declined
    else ApiKeys::Request.open? ? :ask : :mail
    end
  end

  # Why the earlier key stopped, or nil.
  def api_key_gone(key)
    return if key.nil? || key.usable?

    key.revoked_at ? t("api_keys.site.gone_taken") : t("api_keys.site.gone_ended", date: api_key_day(key.ends_on))
  end

  def api_key_day(day) = l(day.to_date, format: "%-d %b %Y")

  # /developers: [name, address], only of what is on.
  def api_addresses
    rows = [[:events, "organizers/{handle}/events"], [:past, "organizers/{handle}/events?past=1"],
            [:info, "events/{link}/info"], [:rounds, "events/{link}/rounds"], [:standings, "events/{link}/standings"]]
    rows.unshift([:tournaments, "tournaments"])
    rows += [[:leagues, "organizers/{handle}/leagues"], [:league, "leagues/{link}/live"]] if Features.on?(:leagues)
    if Features.on?(:circuits)
      rows += [[:circuits, "organizers/{handle}/circuits"], [:circuit, "circuits/{id}/standings"]]
    end
    (rows + [[:player, "players/{handle}"]]).map { |name, path| [name, "/api/v1/#{path}"] }
  end

  # The next events first, then what has standings, by kind.
  def api_box_options(box)
    grouped =
      box.grouped.except(:next).transform_values { |choices| choices.map { |one| [one.name, one.value] } }
        .transform_keys { |kind| t("api_keys.site.standings.#{kind}") }
    safe_join([options_for_select([[t("api_keys.site.next"), "next"]], box.choice.value),
               grouped_options_for_select(grouped, box.choice.value)])
  end

  def api_box_code(path)
    %(<iframe src="#{request.base_url}#{path}" width="100%" height="520" style="border:0"></iframe>)
  end
end

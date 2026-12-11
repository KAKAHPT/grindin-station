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
end

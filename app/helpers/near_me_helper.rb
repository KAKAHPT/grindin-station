# frozen_string_literal: true

# The Near me filter (NearMe, shared/_near_field) and what it adds to the cards.
module NearMeHelper
  # The controllers with these lists have their own (NearMeFilter).
  def near_me = nil

  # The field for shared/_filter_bar.
  def near_filter_field
    [:near, :near, NearMe::DISTANCES.map { |distance| [near_distance_label(distance), distance] }, near_me&.distance,
     t("near.title")]
  end

  def near_distance_label(distance) = distance == "any" ? t("near.any") : t("near.within", km: distance)

  # "Lisboa · 23 km away"; the text alone when how far is not known or Near me is off. Under 2 km the place is not
  # exact enough for a number. On a line that is cut short the text gives way, never the distance.
  def near_line(text, distance)
    return text unless distance

    away = distance < 2 ? t("near.close") : t("near.away", km: number_with_delimiter(distance))
    tag.span(text, class: "near-text") + tag.span(" · #{away}", class: "near-km", data: { near_km: true })
  end

  # A list's kept params without Near me: its order goes with it.
  def without_near(base) = base[:sort] == "near" ? base.except(:sort) : base
end

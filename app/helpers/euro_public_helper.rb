# frozen_string_literal: true

# The public Euro page's qualified players: names, profile links and event links.
module EuroPublicHelper
  # A qualified player's name on the public page: a removed account reads "Removed player".
  def euro_qualified_name(ticket) = ticket.player&.name || t("accounts.removed_player")

  # The name, linked with the @handle only when the profile is public.
  def euro_qualified_player(ticket)
    user = ticket.player&.user
    name = tag.b(euro_qualified_name(ticket))
    return name unless euro_public_profile?(user)

    link_to(safe_join([name, tag.small("@#{user.handle}")], " "),
            profile_path(user.handle, locale: params[:locale]), class: "eu-qname")
  end

  def euro_public_profile?(user)
    user.present? && user.visibility == "public" && user.handle.present? && !user.anonymized?
  end

  def euro_event_name(entry) = entry.event&.name || t("euro.removed_event")

  # The tournament's page, unless it is gone or hidden.
  def euro_event_link(entry)
    event = entry.event
    return euro_event_name(entry) if event.nil? || ::Event::HIDDEN_STATES.include?(event.state)

    link_to event.name, play_event_path(event.slug, locale: params[:locale])
  end
end

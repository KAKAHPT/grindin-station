# frozen_string_literal: true

# The card a pasted link turns into on Discord, WhatsApp and the social networks (Open Graph: a
# league's link showed no picture). Every layout draws it (layouts/_share_card); a page with its own picture and line
# gives them here, else the card shows the site's picture (public/og.jpg) and the page's description.
module SocialCardHelper
  # The size the chats show large: an event's banner is cut to it, a circuit's wide banner only made to fit.
  CARD = [1200, 630].freeze
  # The site's own picture. Its address carries a version, as the home screen icon's (ViewportHelper): the chats keep a
  # picture by its address, so a new one under the old name would never show.
  SITE_PICTURE = "/og.jpg?v=#{Digest::SHA256.file(Rails.public_path.join('og.jpg')).hexdigest.first(8)}".freeze

  def site_picture_url = "#{request.base_url}#{SITE_PICTURE}"

  # Called by a page (or its layout) before the head is drawn. fit: :fill cuts the picture to 1200 × 630, :inside keeps
  # its shape (a circuit's 4:1 banner). line is what somebody typed: a flush keeps it as given, so it is escaped here.
  def social_card(picture: nil, line: nil, fit: :fill)
    if picture&.attached? && picture.variable?
      resize = fit == :fill ? { resize_to_fill: CARD } : { resize_to_limit: CARD }
      content_for :og_image, rails_storage_proxy_url(picture.variant(**resize, format: :jpeg, saver: { quality: 82 })),
                  flush: true
      content_for :og_image_sized, "1", flush: true if fit == :fill
    end
    content_for :og_description, ERB::Util.html_escape(line), flush: true if line.present?
  end

  # A tournament's or a league's card: its banner and "20 Mar 2027 · Lisboa · cEDH".
  def event_social_card(event)
    social_card(picture: event.cover, line: event_share_line(event))
  end

  def event_share_line(event)
    date = event_date(event, "%-d %b %Y") if event.date_tba || event.start_time
    [date, ticket_city(event), event_format_label(event)].compact_blank.join(" · ")
  end
end

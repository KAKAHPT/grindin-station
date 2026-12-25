# frozen_string_literal: true

module PostsHelper
  # The post's text with @handles linked to the profiles that exist; everything else escaped.
  def post_body_html(post, mentioned = nil)
    mentioned ||= User.where(handle: post.mentioned_handles).index_by(&:handle)
    safe_join(post.body.to_s.split(/(@[a-z0-9-]{3,30})\b/).map { |piece| mention_link(piece, mentioned) })
  end

  # The feed URL with the current filters, changed by the given keys (nil drops one).
  def feed_url_with(feed, **changes)
    feed_path(**feed.url_params.merge(locale: params[:locale]).merge(changes).compact)
  end

  # The feed with one of its views (Posts::Feed::VIEWS), the other filters kept.
  def feed_view_path(feed, view)
    feed_url_with(feed, scope: view.to_s == "following" ? "following" : "everyone",
                        mine: ("1" if view.to_s == "mine"), mentions: ("1" if view.to_s == "mentions"))
  end

  # What narrows the feed, each with its text, the feed without it and, for a circuit or an event, its page.
  # in_filters: the filters box shows it too, so only a phone, where that box is closed, needs the chip.
  FeedChip = Data.define(:text, :without, :path, :in_filters)

  def feed_chips(feed)
    pages = feed_chip_pages(feed)
    feed.url_params.except(:scope).filter_map do |name, value|
      text = feed_chip_text(feed, name, value)
      next unless text

      FeedChip.new(text: text, without: feed_url_with(feed, name => nil), path: pages[name],
                   in_filters: feed_filter_shown?(name))
    end
  end

  # How long ago, short: "now", "5 min", "3 h", "6 days", then the date.
  POST_TIMES = { days: 1.day, hours: 1.hour, minutes: 1.minute }.freeze

  def post_time(time)
    ago = Time.current - time
    return l(time.to_date, format: time.year == Time.current.year ? "%-d %b" : "%-d %b %Y") if ago >= 30.days

    unit, length = POST_TIMES.find { |_, part| ago >= part }
    unit ? t("feed.ago.#{unit}", count: (ago / length).floor) : t("feed.ago.now")
  end

  def post_time_tag(post)
    time = post.created_at
    tag.time(post_time(time), datetime: time.iso8601, title: l(time, format: :short), class: "fd-t")
  end

  private

  # A circuit and an event come by link only; the format's field is there only while 1v1 is on.
  def feed_filter_shown?(name)
    %i[circuit event].exclude?(name) && (name != :play || Features.on?(:one_v_one))
  end

  def feed_chip_pages(feed)
    { circuit: (circuit_path(feed.circuit, locale: params[:locale]) if feed.circuit),
      event: (event_page_path(feed.event, params[:locale]) if feed.event) }
  end

  def feed_chip_text(feed, name, value)
    case name
    when :circuit, :event, :organizer then feed.public_send(name)&.name
    when :mine, :mentions then t("feed.views.#{name}")
    when :sort then t("feed.sort.top")
    when :play then play_label(value)
    end
  end

  def mention_link(piece, mentioned)
    user = piece.start_with?("@") && mentioned[piece.delete_prefix("@")]
    return piece unless user

    link_to(piece, profile_path(user.handle, locale: params[:locale]), class: "fd-mention")
  end
end

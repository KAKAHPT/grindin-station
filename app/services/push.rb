# frozen_string_literal: true

# Phone notices (Web Push): a few of the bell's notices also on the lock screen of the devices a
# person turned them on for (PushSubscription). It starts from the bell rows just written, so it reaches exactly the
# people the bell does. One secret, VAPID_PRIVATE_KEY; without it nothing of this exists on the site.
module Push
  # The bell kinds that are pushed, and for how long each is worth showing. A new kind is a line here and its words
  # and link in Push::Notice.
  KINDS = {
    "round_published" => 1.hour, "event_message" => 1.hour, "staff_message" => 1.hour,
    "result_contested" => 30.minutes, "waitlist_promoted" => 1.day, "waitlist_invited" => 1.day,
    "table_result_missing" => 30.minutes, "head_judge_asked" => 30.minutes,
    "judge_call" => JudgeCall::ANSWER_WINDOW, "table_contested" => JudgeCall::ANSWER_WINDOW,
    "announcement" => 1.day
  }.freeze

  # The push services of the browsers. The address comes from the browser, so the server posts to no other host.
  HOSTS = /
    \A(?:fcm\.googleapis\.com|(?:[a-z0-9-]+\.)+(?:push\.services\.mozilla\.com|push\.apple\.com|notify\.windows\.com))\z
  /x

  # Too many requests, down, or no answer: worth another try.
  class Unavailable < StandardError; end

  # The device no longer has notices on.
  class Gone < StandardError; end

  # Anything else; the message names the host and the status only.
  class Refused < StandardError; end

  extend self

  def configured? = Vapid.key?

  # The address as a URI, or nil unless it is a push service's over https.
  def endpoint(url)
    uri = URI.parse(url.to_s)
    uri if uri.is_a?(URI::HTTPS) && uri.port == 443 && uri.userinfo.nil? && HOSTS.match?(uri.host.to_s)
  rescue URI::InvalidURIError
    nil
  end

  # The browsers' base64 (URL alphabet, with or without padding); "" when it is not.
  def decode(text)
    Base64.urlsafe_decode64(text.to_s)
  rescue ArgumentError
    ""
  end

  def encode(bytes) = Base64.urlsafe_encode64(bytes, padding: false)

  # Pushes the bell rows just written, once everything about them is saved.
  def later(kind, notification_ids)
    return if notification_ids.empty? || !KINDS.key?(kind) || !configured?

    rang_at = Time.current.to_i
    ActiveRecord.after_all_transactions_commit do
      Notifications::PushJob.perform_later(notification_ids, rang_at)
    end
  end

  # Two players changed seats in a round already out: each gets their table again, in place of the wrong one.
  def seats_changed(round, participant_ids)
    return unless round.published? && round.finished_at.nil?

    users = EventParticipant.where(id: participant_ids).joins(:player).where.not(players: { user_id: nil })
      .pluck("players.user_id")
    ids = Notification.where(kind: "round_published", subject: round, user_id: users).ids
    later("round_published", ids)
  end
end

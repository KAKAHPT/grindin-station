# frozen_string_literal: true

module Push
  # What the lock screen shows for one bell notice, in the device's language: { title:, body:, tag:, url:, icon: }, or
  # nil when what it was about is gone. A round names the person's table and seat as they are when it is sent. The tag
  # is one per event for rounds, so a new round, or the same one drawn again, takes the place of the one before.
  class Notice
    NAME = 80
    MESSAGE = 300
    ICON = "/icon.png?v=#{Digest::SHA256.file(Rails.public_path.join('icon.png')).hexdigest.first(8)}".freeze
    # Chrome on Android offers the Home screen only to a site with an icon of 192 px and one of 512.
    SMALL_ICON = "/icon-192.png?v=#{Digest::SHA256.file(Rails.public_path.join('icon-192.png')).hexdigest.first(8)}".freeze

    def self.for(notification, locale) = I18n.with_locale(locale) { new(notification, locale).to_h }

    def initialize(notification, locale)
      @kind = notification.kind
      @user_id = notification.user_id
      @subject = notification.subject
      @event = @subject.is_a?(Event) ? @subject : @subject.try(:event)
      @locale = locale
    end

    def to_h
      return site_words if @subject.is_a?(Announcement)
      return if @event.nil?

      title, body = @kind == "round_published" ? round_words : [event_name, words]
      { title: title, body: body, tag: tag, url: url, icon: ICON }
    end

    private

    # What the site itself says (Admin → Notices): it opens the list of notices, where its link is.
    def site_words
      { title: I18n.t("app.name"), body: @subject.body, tag: tag,
        url: routes.notifications_path(locale: @locale), icon: ICON }
    end

    def event_name = @event.name.truncate(NAME)

    def tag = @kind == "round_published" ? "round-#{@event.id}" : "#{@kind}-#{@subject.id}"

    # "Round 3 · Table 7" and "Seat 2 · Lisbon Open"; a bye says so.
    def round_words
      table, seat = @subject.seatings.joins(:pod, event_participant: :player).where(players: { user_id: @user_id })
        .pick("pods.number", "seatings.order")
      return [@subject.display_name, "#{I18n.t('play.tables.bye')} · #{event_name}"] unless table

      # A 1v1 table's seats mean nothing and are shown nowhere.
      seat_words = "#{I18n.t('play.tables.seat')} #{seat}" unless @event.one_v_one?
      ["#{@subject.display_name} · #{I18n.t('play.tables.table')} #{table}",
       [seat_words, event_name].compact.join(" · ")]
    end

    def words
      case @kind
      when "event_message" then @subject.body.truncate(MESSAGE)
      when "staff_message"
        I18n.t("phone_notices.staff_message", name: @subject.user&.name, message: @subject.body.truncate(MESSAGE))
      when "judge_call", "head_judge_asked" then judge_call_words
      when "table_result_missing" then I18n.t("phone_notices.table_result_missing", table: table_number)
      else I18n.t("notifications.kinds.#{@kind}", event: event_name, table: table_number)
      end
    end

    def judge_call_words
      return I18n.t("phone_notices.#{@kind}_table", table: table_number) if table_number

      I18n.t("notifications.kinds.#{@kind}", event: event_name)
    end

    def table_number = @table_number ||= (@subject.is_a?(Pod) ? @subject : @subject.try(:pod))&.number

    def url
      case @kind
      when "staff_message", "judge_call", "table_contested", "head_judge_asked" then judge_center
      when "round_published", "result_contested", "table_result_missing" then table_page
      else event_page
      end
    end

    def routes = Rails.application.routes.url_helpers

    def league? = @event.is_a?(League)

    def judge_center
      return routes.organizer_league_path(@event, tab: "judge", locale: @locale) if league?

      routes.organizer_tournament_judge_calls_path(@event, locale: @locale)
    end

    def table_page
      return routes.league_path(@event.slug, tab: "mine", locale: @locale) if league?

      routes.play_me_path(@event.slug, locale: @locale)
    end

    def event_page
      league? ? routes.league_path(@event.slug, locale: @locale) : routes.play_event_path(@event.slug, locale: @locale)
    end
  end
end

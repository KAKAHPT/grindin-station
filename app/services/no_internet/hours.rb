# frozen_string_literal: true

module NoInternet
  # When things happened, for KeepAsPlayed: what the computer's log says (by the site's clock), else what the site had.
  class Hours
    def initialize(event, log)
      @event = event
      @site = {}
      @log = log.actions.zip(log.times(from: event.created_at))
    end

    # A round's hours on the site, before they are taken away.
    def keep(round) = @site[round.number] = [round.started_at, round.finished_at]

    def started(number) = last("clock", "round", number) || @site[number]&.first || closed(number)
    def closed(number) = last("close", "round", number) || @site[number]&.last || Time.current

    # [when, why] a player left.
    def drop(player_id)
      action, time = @log.rfind { |entry, _| entry["do"] == "drop" && entry["player"] == player_id }
      [time || Time.current, action&.fetch("reason", nil) || "drop"]
    end

    private

    def last(name, field, value)
      @log.rfind { |action, _| action["do"] == name && action[field] == value }&.last
    end
  end
end

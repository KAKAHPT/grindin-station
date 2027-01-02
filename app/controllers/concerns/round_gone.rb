# frozen_string_literal: true

# The round the address names is not in the tournament any more: a player left or came back before it was out, or a
# result was corrected, so its pairings were made again; or it was undone. The page goes to the round there is.
module RoundGone
  extend ActiveSupport::Concern

  class Error < StandardError; end

  included do
    rescue_from(Error) { to_the_round_there_is }
  end

  private

  # A dialog's own request cannot leave the page: it asks the page to load again, which comes here once more.
  def to_the_round_there_is
    if turbo_frame_request_id == "modal"
      refresh = helpers.turbo_frame_tag("modal") { helpers.tag.public_send(:"turbo-stream", action: "refresh") }
      return render(html: refresh, layout: false)
    end

    event = load_tournament
    latest = event.rounds.max_by(&:number)
    # With none left, round 1 was undone: the tournament is before its start.
    return redirect_to([:organizer, event], alert: t("rounds.taken_back")) unless latest

    redirect_to [:organizer, event, latest.becomes(Round)], alert: t("rounds.made_again")
  end

  def round_there(tournament, id) = tournament.rounds.find_by(id: id) || raise(Error)
end

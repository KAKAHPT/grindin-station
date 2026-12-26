# frozen_string_literal: true

# A key just made is shown in the answer to the press that made it and nowhere else: a window put on the page by a turbo
# stream, never kept (no-store), never in the flash (it lives in a cookie). shown_once_controller.js opens it and takes
# it off the page when it closes.
module ShownOnce
  extend ActiveSupport::Concern

  private

  # Without Turbo the key would be made and nobody would see it.
  def needs_turbo
    head :not_acceptable unless request.format.turbo_stream?
  end

  # refresh: [the id around the part of the page that changes too, its partial]. An update, not a replace: that one
  # keeps what was typed (application.js), and a second press would make the key again.
  def show_once(token, title:, refresh:)
    no_store
    render turbo_stream: [turbo_stream.update(refresh.first, partial: refresh.last),
                          turbo_stream.update("api_key_made", partial: "api_keys/made",
                                                              locals: { token: token, title: title })]
  end
end

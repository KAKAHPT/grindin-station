# frozen_string_literal: true

module StreamKit
  # Tells the docks and the page in OBS that the stream changed, never what changed: each asks for it with its own key.
  # The ticket comes with that answer, so nobody listens without having been let in.
  class Channel < ApplicationCable::Channel
    def subscribed
      kit = Features.on?(:stream_kit) && Kit.for_channel(params[:ticket])
      kit ? stream_for(kit) : reject
    end
  end
end

# frozen_string_literal: true

# The commander names offered while a player (or the staff) types in a Commander field: JSON, from the site's own
# copy of the list. An empty list (a new site) asks for the first sync.
class CommandersController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 1000, within: 1.minute, by: -> { request.remote_ip }, with: lambda {
    render json: [], status: :too_many_requests
  }

  def index
    first_sync if CommanderCard.none?
    expires_in 5.minutes, public: true
    render json: CommanderCard.suggest(params[:q])
  end

  private

  def first_sync
    return unless Rails.cache.write("commander_cards:first_sync", true, expires_in: 10.minutes, unless_exist: true)

    Commanders::SyncCardsJob.perform_later
  end
end

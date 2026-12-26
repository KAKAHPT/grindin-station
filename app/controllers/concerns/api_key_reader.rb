# frozen_string_literal: true

# A request to the public API that comes with a key, `Authorization: Bearer gs_…` (ApiKey, owner, 2026-12-26). Any other
# Authorization is as good as none. A good key counts as used and its answers are nobody else's; a bad one is refused,
# and so is a key sent by a web page (Origin), where any visitor could copy it. With the module off keys do nothing.
module ApiKeyReader
  extend ActiveSupport::Concern

  private

  def api_key
    return @api_key if defined?(@api_key)

    @api_key = (ApiKey.for(api_token) if api_token)
  end

  def api_token
    return @api_token if defined?(@api_token)

    sent = request.authorization.to_s[/\ABearer (\S+)\z/, 1]
    @api_token = (sent if sent&.start_with?(ApiKey::PREFIX) && Features.on?(:api))
  end

  def use_api_key
    return if api_token.nil?
    return refuse_key("server_only", :forbidden) if request.origin.present?
    return refuse_key("invalid_key", :unauthorized) if api_key.nil?

    api_key.used!
  end

  def need_api_key
    refuse_key("key_needed", :unauthorized) if api_key.nil?
  end

  def refuse_key(error, status)
    response.cache_control.clear
    no_store
    render json: { error: error }, status: status
  end

  # A public profile beside each player, for the feeds that take it.
  def key_profiles = api_key ? { profiles: Feeds::PublicProfiles.new(request.base_url) } : {}
end

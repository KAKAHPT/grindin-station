# frozen_string_literal: true

# cedhpt.com link, the player's side (see CedhptLink). cedhpt.com sends a signed-in player to
# GET /link/cedhpt?nonce=…&name=…; they sign in here if needed (require_authentication brings them back), read what
# is shared and press Link or Cancel. Both go back to cedhpt.com's fixed address (RETURN_URL, never one from the
# request), with the nonce for cedhpt.com's server to claim. /account shows the link and unlinks it.
class CedhptLinksController < ApplicationController
  RETURN_URL = ENV.fetch("CEDHPT_LINK_RETURN", "https://cedhpt.com/api/grindin_link.php")

  layout "auth"
  rate_limit to: 10, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_to account_path(section: "links"), alert: t("cedhpt_links.flash.too_many") }

  def show
    @nonce = params[:nonce].to_s
    @name = params[:name].to_s.squish.first(CedhptLink::NAME_MAX)
    @valid = CedhptLink.secret?(@nonce)
    render status: (@valid ? :ok : :unprocessable_content)
  end

  def create
    nonce = params.expect(:nonce).to_s
    unless CedhptLink.secret?(nonce)
      return redirect_to(account_path(section: "links"), alert: t("cedhpt_links.flash.expired"))
    end

    link = CedhptLink.confirm!(user: current_user, nonce: nonce, name: params[:name])
    Audit.record(:cedhpt_linked, subject: link, cedhpt_name: link.cedhpt_name)
    redirect_to back_to_cedhpt(nonce: nonce), allow_other_host: true
  end

  def destroy
    link = current_user.cedhpt_link
    if link
      link.destroy
      Audit.record(:cedhpt_unlinked, subject: current_user, cedhpt_name: link.cedhpt_name)
    end
    redirect_to account_path(locale: params[:locale], section: "links"), bell_notice: t("cedhpt_links.flash.unlinked")
  end

  private

  def back_to_cedhpt(**query)
    "#{RETURN_URL}?#{{ action: 'callback' }.merge(query).to_query}"
  end
  helper_method :back_to_cedhpt
end

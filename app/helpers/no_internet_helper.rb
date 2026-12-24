# frozen_string_literal: true

# Emergency mode (NoInternet) on the site's own pages: the line on the organizer's round page, the banner of an event a
# computer is running, "a computer is running this event" set from a phone. With the module off and no such event
# these say no without asking the database for anything.
module NoInternetHelper
  # A computer: a wide window and no touch screen as its main pointer (the line's script asks the same).
  COMPUTER_ONLY = "max-lg:hidden pointer-coarse:hidden"
  # Phones and tablets, where the line is not.
  PHONE_ONLY = "lg:not-pointer-coarse:hidden"

  # The line and the phone's button: for who may run the event without internet, while no computer does.
  def no_internet_offered?(event, role)
    NoInternet.on? && !event.no_internet_held? && role.in?(NoInternet::ROLES) && NoInternet.fits?(event)
  end

  # Who may take the event back (NoInternet::HoldsController#destroy).
  def no_internet_take_back?(role) = role == "organizer" || current_user&.admin?

  # The emergency page, on this event. After the "#" so that the page kept in the browser is the same for every event.
  def emergency_page_path(event) = "/no-internet/##{event.id}"

  # On the page a person lands on after signing out or deleting the account: what this computer was prepared with does
  # not stay for the next. Also once the module has been switched off: computers may have been prepared before.
  def no_internet_forget_tag
    return unless flash[:notice].in?([t("flash.notice.signed_out"), t("accounts.flash.deleted")])
    return unless NoInternet.on? || Features.switched?(:no_internet)

    javascript_include_tag "no_internet/forget", type: "module", preload_links_header: false,
                                                 data: { no_internet_store: asset_path("no_internet/store.js") }
  end

  # The address as people type it, for the texts.
  def no_internet_address = "#{request.host_with_port}/no-internet"

  # "24 Dec, 15:42", in the event's own hours.
  def no_internet_time(event, time) = event_time(event, time.in_time_zone(event.local_zone), "%-d %b, %H:%M")

  # What pressing "Take the event back" means: since when the computer has the event, where the site stopped, what is
  # lost. hold: nil when only the mark is left on the event.
  def no_internet_take_back_text(event, hold)
    since = t("no_internet.site.held.confirm_since", time: no_internet_time(event, hold.taken_at)) if hold
    round = event.rounds.max_by(&:number)&.number.to_i
    [since, t("no_internet.site.held.confirm", number: round)].compact.join(" ")
  end
end

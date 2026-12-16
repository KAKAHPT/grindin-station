# frozen_string_literal: true

# Road to the cEDH European Championship (module `road`, 2026-12-16): cEDH tournaments marked by their organizers as
# qualifiers, with a number of tickets each. Separate from the Euro module's tickets (Euro::Ticket).
module Road
  # Days the organizers have to pick the holders after a qualifier ends; then Grindin gives the empty tickets.
  PICK_DAYS = 7

  # The Road page's list in a request (Played or not, the country filter), for coming back to it.
  def self.back_params(params)
    { show: ("played" if params[:show] == "played"), country: Board.country_code(params[:country]) }.compact
  end
end

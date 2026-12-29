# frozen_string_literal: true

# The people offered under a field while one types a name (people_picker_controller.js): only to whoever adds somebody
# there (People::Place), never an e-mail, never a private profile.
class PeopleController < ApplicationController
  rate_limit to: 120, within: 1.minute, by: -> { current_user.id },
             with: -> { render json: [], status: :too_many_requests }

  def index
    place = People::Place.for(params[:for].to_s, params[:id].to_s, current_user)
    return render json: [], status: :not_found unless place

    response.headers["Cache-Control"] = "no-store"
    render json: rows(place)
  end

  private

  def rows(place)
    users = People::Search.call(place.users.preload(WhoHelper::AVATAR), params[:q])
    notes = place.notes(users)
    users.map { |user| helpers.person_row(user, note: notes[user.id]) }
  end
end

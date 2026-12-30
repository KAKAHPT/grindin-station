# frozen_string_literal: true

# Near me and Sort by on the lists of events, circuits and organizers (NearMe, NearMeHelper).
module NearMeFilter
  extend ActiveSupport::Concern

  included { helper_method :near_me, :known_sort }

  private

  # Nil until the browser has said where it is and a distance is picked (?near=).
  def near_me
    return @near_me if defined?(@near_me)

    @near_me = NearMe.read(cookies[NearMe::COOKIE], params[:near])
  end

  # A list's order from ?sort=, the first one unless it is known; nearest first needs Near me.
  def known_sort(sorts)
    sort = params[:sort].to_s.presence_in(sorts)
    sort && (sort != "near" || near_me) ? sort : sorts.first
  end
end

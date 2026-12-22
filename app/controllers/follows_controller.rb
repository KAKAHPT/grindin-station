# frozen_string_literal: true

# Follow / unfollow a person by handle; comes back to where the button was.
class FollowsController < ApplicationController
  def create
    user = visible_user
    # With the feed off only organizers can be followed: following a player would do nothing.
    raise ActiveRecord::RecordNotFound unless Features.on?(:feed) || public_organizer?(user)

    current_user.follows.find_or_create_by!(followed: user) unless user == current_user
    key = user.organizer? ? "follows.following_organizer" : "follows.following"
    redirect_back_or_to(back_page(user), bell_notice: t(key, name: shown_name(user)))
  end

  def destroy
    user = visible_user
    current_user.follows.where(followed: user).destroy_all
    redirect_back_or_to(back_page(user), bell_notice: t("follows.unfollowed", name: shown_name(user)))
  end

  private

  # A hidden profile is unknown here too, so this cannot confirm that a handle exists. An organizer's page (/o/:handle)
  # is public whatever their profile's visibility, so an organizer can always be followed from it.
  def visible_user
    user = User.find_by(handle: params.expect(:handle))
    raise ActiveRecord::RecordNotFound unless user&.profile_visible_to?(current_user) || public_organizer?(user)

    user
  end

  # Without a page to go back to: the profile, or the organizer's page when only that one is public.
  def back_page(user)
    user.profile_visible_to?(current_user) ? profile_path(user.handle) : organizer_profile_path(user.handle)
  end

  # An organizer by the name on their page, never the account's (their profile may be private).
  def shown_name(user) = public_organizer?(user) ? user.event_organizer.name : user.display_name

  def public_organizer?(user)
    user.present? && !user.anonymized? && user.event_organizer.present? && Features.on?(:organizers)
  end
end

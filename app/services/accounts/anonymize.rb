# frozen_string_literal: true

module Accounts
  # Account deletion: strips the user's personal data but keeps the row, so its player, event
  # participations and results stay intact (and keep their key) under the name "Removed player".
  class Anonymize
    def self.call(user:) # rubocop:disable Metrics/MethodLength
      User.transaction do
        forget_links(user)
        user.sign_out_everywhere!
        user.judge_requests.destroy_all
        end_organizer_extras(user.event_organizer) if user.event_organizer
        purge_images(user)
        leave_teams(user)
        user.update!(removed_attributes)
        # A fresh key, so nothing links the removed player to its old identity.
        user.player&.update!(wizards_email: nil, key: "removed-#{SecureRandom.hex(12)}")
      end
      user
    end

    # The Stream Kit and the API's key, with the requests for them.
    def self.end_organizer_extras(organizer)
      organizer.stream_kit&.destroy!
      organizer.api_key&.destroy!
      organizer.update!(stream_kit_asked_at: nil, stream_kit_declined_at: nil, api_declined_at: nil,
                        **ApiKeys::Request::NOTHING)
    end
    private_class_method :end_organizer_extras

    # Sign-in identities go, and cedhpt.com loses its key to the removed player's results.
    def self.forget_links(user)
      user.identities.destroy_all
      CedhptLink.where(user: user).delete_all
    end
    private_class_method :forget_links

    # Owned teams pass to their oldest member (or go with their last one); memberships go with the user, and so do
    # the European Championship roles.
    def self.leave_teams(user)
      user.owned_teams.find_each(&:hand_over!)
      user.team_memberships.destroy_all
      Euro::Roles::EndAll.call(user: user)
    end
    private_class_method :leave_teams

    def self.purge_images(user)
      user.avatar.purge_later if user.avatar.attached?
      user.banner.purge_later if user.banner.attached?
    end
    private_class_method :purge_images

    def self.removed_attributes
      { name: "Removed player", email_address: "deleted-#{SecureRandom.uuid}@removed.invalid",
        password: SecureRandom.base58(32), password_set: false, admin: false, handle: nil, bio: nil, country: nil,
        unconfirmed_email: nil, banner_position: nil,
        team: nil, anonymized_at: Time.current, **removed_judge_attributes }
    end
    private_class_method :removed_attributes

    # The judge badge and its answers (judge profile, 2026-12-09).
    def self.removed_judge_attributes
      { judge_since: nil, judge_kind: nil, judge_programme: nil, judge_level: nil, judge_country: nil,
        judge_languages: nil, judge_verified_at: nil, judge_public: false }
    end
    private_class_method :removed_judge_attributes
  end
end

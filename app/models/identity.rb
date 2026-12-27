# frozen_string_literal: true

# An external sign-in account (Google, Discord) linked to a user.
class Identity < ApplicationRecord
  belongs_to :user

  validates :provider, :uid, presence: true
  validates :uid, uniqueness: { scope: :provider }

  after_destroy :touch_user, if: -> { provider == "discord" && !destroyed_by_association }
  # An event may show the Discord name: another one, or none any more, is a change to its players (Feeds.last_change).
  after_save :touch_user, if: -> { provider == "discord" && saved_change_to_name? }

  private

  def touch_user = user.touch # rubocop:disable Rails/SkipsModelValidations
end

# frozen_string_literal: true

# How many times a key was used on a day (ApiKey#used!); Admin::TrimJob forgets the old ones.
class ApiKeyUse < ApplicationRecord
  KEEP = 30.days

  belongs_to :api_key

  def self.trim! = where(day: ...KEEP.ago.to_date).delete_all
end

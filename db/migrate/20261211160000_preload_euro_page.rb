# frozen_string_literal: true

# Owner, 2026-12-11: filled the championship's public page with its logo, banner, photos and texts, on staging and
# the real site. The service and its files (Euro::Defaults, db/euro_defaults) were removed on 2026-12-17 after both
# had run this, so a fresh database starts from an empty championship.
class PreloadEuroPage < ActiveRecord::Migration[8.1]
  def up; end

  def down; end
end

# frozen_string_literal: true

# Owner, 2026-12-11: the championship's public page comes with its logo, banner, photos and texts; only what is
# still empty is filled (Euro::Defaults), so nothing changed in Eurostaff is touched. Nothing to undo. Not in the
# test database, whose tests start from an empty championship.
class PreloadEuroPage < ActiveRecord::Migration[8.1]
  def up
    return if Rails.env.test?

    Euro::Championship.reset_column_information
    Euro::Defaults.apply
  end

  def down; end
end

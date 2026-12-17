# frozen_string_literal: true

# Moxfield decks (2026-12-09): sent the deploy-day bell notice once, on staging and the real site. The service that
# sent it (Decklists::Rollout) was removed on 2026-12-17 after both had run this, so a fresh database does nothing.
class RunDecklistsRollout < ActiveRecord::Migration[8.1]
  def up; end

  def down; end
end

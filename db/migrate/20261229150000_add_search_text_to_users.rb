# frozen_string_literal: true

# The names offered while one types (People::Search): each account's name and handle in plain small letters, kept by the
# database itself, with an index for any part of it. event_staff.by_name: the person was picked by name, so the event's
# owner does not know their e-mail and the Staff page keeps it hidden.
class AddSearchTextToUsers < ActiveRecord::Migration[8.1]
  PLAIN = "translate(lower(regexp_replace(normalize(name || ' ' || coalesce(handle, ''), NFD), " \
          "'[\\u0300-\\u036f]', '', 'g')), 'øłđðħıØŁĐÐĦ', 'olddhiolddh')"

  def change
    enable_extension "pg_trgm"
    add_column :users, :search_text, :virtual, type: :string, as: PLAIN, stored: true
    add_index :users, :search_text, using: :gin, opclass: :gin_trgm_ops
    add_column :event_staff, :by_name, :boolean, default: false, null: false
    reversible { |change| change.up { hide_collaborators } }
  end

  private

  # Whoever is on the staff for organizing the event together was invited by name too.
  def hide_collaborators
    execute <<~SQL.squish
      UPDATE event_staff SET by_name = true
      WHERE id IN (SELECT event_staff_id FROM event_collaborations WHERE event_staff_id IS NOT NULL)
    SQL
  end
end

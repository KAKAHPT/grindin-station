# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2027_01_01_180000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"
  enable_extension "pgcrypto"
  enable_extension "postgis"

  create_table "active_storage_attachments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.uuid "record_id", null: false
    t.uuid "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "activity_dismissals", force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "key", null: false
    t.datetime "dismissed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "key"], name: "index_activity_dismissals_on_user_id_and_key", unique: true
  end

  create_table "announcements", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "place", null: false
    t.string "audience", null: false
    t.string "kind"
    t.text "body_en", null: false
    t.text "body_pt"
    t.text "body_es"
    t.string "link"
    t.datetime "starts_at"
    t.datetime "ends_at"
    t.datetime "taken_down_at"
    t.integer "recipients_count"
    t.uuid "sent_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "recipient_id"
    t.index ["recipient_id"], name: "index_announcements_on_recipient_id"
    t.index ["sent_by_id"], name: "index_announcements_on_sent_by_id"
  end

  create_table "api_key_uses", force: :cascade do |t|
    t.uuid "api_key_id", null: false
    t.date "day", null: false
    t.integer "count", default: 0, null: false
    t.index ["api_key_id", "day"], name: "index_api_key_uses_on_api_key_id_and_day", unique: true
  end

  create_table "api_keys", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "site"
    t.uuid "event_organizer_id"
    t.string "digest"
    t.string "last4"
    t.datetime "made_at"
    t.date "ends_on"
    t.date "last_used_on"
    t.datetime "revoked_at"
    t.uuid "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_api_keys_on_created_by_id"
    t.index ["digest"], name: "index_api_keys_on_digest", unique: true
    t.index ["event_organizer_id"], name: "index_api_keys_on_event_organizer_id", unique: true
  end

  create_table "audit_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "action", null: false
    t.uuid "actor_user_id"
    t.string "subject_type"
    t.uuid "subject_id"
    t.uuid "event_id"
    t.string "ip"
    t.string "request_id"
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["action"], name: "index_audit_events_on_action"
    t.index ["actor_user_id"], name: "index_audit_events_on_actor_user_id"
    t.index ["created_at"], name: "index_audit_events_on_created_at"
    t.index ["event_id"], name: "index_audit_events_on_event_id"
  end

  create_table "cedhpt_links", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "cedhpt_name", limit: 100
    t.datetime "claimed_at"
    t.datetime "confirmed_at", null: false
    t.datetime "created_at", null: false
    t.string "nonce_digest"
    t.string "token_digest"
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["nonce_digest"], name: "index_cedhpt_links_on_nonce_digest", unique: true
    t.index ["token_digest"], name: "index_cedhpt_links_on_token_digest", unique: true
    t.index ["user_id"], name: "index_cedhpt_links_on_user_id", unique: true
  end

  create_table "circuit_final_removals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circuit_id", null: false
    t.uuid "player_id", null: false
    t.uuid "removed_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["circuit_id", "player_id"], name: "index_circuit_final_removals_on_circuit_id_and_player_id", unique: true
    t.index ["player_id"], name: "index_circuit_final_removals_on_player_id"
    t.index ["removed_by_id"], name: "index_circuit_final_removals_on_removed_by_id"
  end

  create_table "circuit_requests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circuit_id", null: false
    t.uuid "event_id", null: false
    t.uuid "requested_by_id", null: false
    t.uuid "decided_by_id"
    t.string "status", default: "pending", null: false
    t.datetime "decided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["circuit_id"], name: "index_circuit_requests_on_circuit_id"
    t.index ["decided_by_id"], name: "index_circuit_requests_on_decided_by_id"
    t.index ["event_id"], name: "index_circuit_requests_on_event_id"
    t.index ["event_id"], name: "index_circuit_requests_one_pending_per_event", unique: true, where: "((status)::text = 'pending'::text)"
    t.index ["requested_by_id"], name: "index_circuit_requests_on_requested_by_id"
  end

  create_table "circuit_standings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "circuit_id", null: false
    t.uuid "player_id", null: false
    t.decimal "points", precision: 10, scale: 2, default: "0.0", null: false
    t.integer "events_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "events_counted", default: 0, null: false
    t.decimal "best_result", precision: 10, scale: 2, default: "0.0", null: false
    t.bigint "tiebreak", default: [], null: false, array: true
    t.index ["circuit_id", "player_id"], name: "index_circuit_standings_on_circuit_id_and_player_id", unique: true
    t.index ["circuit_id"], name: "index_circuit_standings_on_circuit_id"
    t.index ["player_id"], name: "index_circuit_standings_on_player_id"
  end

  create_table "circuits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.uuid "event_organizer_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "featured", default: false, null: false
    t.jsonb "points_rules", default: {"mode" => "by_size", "tiers" => [{"name" => "Bronze", "first" => 1000, "min_players" => 1, "rest_of_cut" => 20, "second_to_fourth" => 50}, {"name" => "Silver", "first" => 1000, "min_players" => 25, "rest_of_cut" => 40, "second_to_fourth" => 100}, {"name" => "Gold", "first" => 1000, "min_players" => 40, "rest_of_cut" => 80, "second_to_fourth" => 200}], "split_final" => true, "best_results" => 3, "participation" => 1}, null: false
    t.boolean "accepts_requests", default: false, null: false
    t.date "starts_on"
    t.date "ends_on"
    t.string "ending", default: "standings", null: false
    t.uuid "final_event_id"
    t.integer "final_spots"
    t.index ["event_organizer_id"], name: "index_circuits_on_event_organizer_id"
    t.index ["featured"], name: "index_circuits_on_featured", where: "featured"
    t.index ["final_event_id"], name: "index_circuits_on_final_event_id", unique: true
  end

  create_table "commander_arts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name_key", null: false
    t.string "card_names", default: [], null: false, array: true
    t.string "art_urls", default: [], null: false, array: true
    t.string "artists", default: [], null: false, array: true
    t.datetime "looked_up_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "colors", array: true
    t.index ["name_key"], name: "index_commander_arts_on_name_key", unique: true
  end

  create_table "commander_cards", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "name_key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name_key"], name: "index_commander_cards_on_name_key", unique: true, opclass: :varchar_pattern_ops
  end

  create_table "community_messages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_organizer_id", null: false
    t.uuid "user_id"
    t.string "body", limit: 300, null: false
    t.integer "recipients_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_organizer_id", "created_at"], name: "index_community_messages_on_event_organizer_id_and_created_at"
    t.index ["user_id"], name: "index_community_messages_on_user_id"
  end

  create_table "csp_reports", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "document_uri"
    t.string "violated_directive"
    t.string "blocked_uri"
    t.string "user_agent"
    t.string "ip"
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_csp_reports_on_created_at"
  end

  create_table "deck_checks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id"
    t.uuid "event_participant_id", null: false
    t.uuid "pod_id"
    t.integer "round_number"
    t.integer "table_number"
    t.string "outcome", null: false
    t.text "body"
    t.datetime "started_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "time_given"
    t.index ["event_id", "created_at"], name: "index_deck_checks_on_event_id_and_created_at"
    t.index ["event_participant_id"], name: "index_deck_checks_on_event_participant_id"
    t.index ["pod_id"], name: "index_deck_checks_on_pod_id"
    t.index ["user_id"], name: "index_deck_checks_on_user_id"
  end

  create_table "decks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "moxfield_id", null: false
    t.string "name"
    t.string "state", default: "importing", null: false
    t.string "failure"
    t.jsonb "data", default: {}, null: false
    t.datetime "imported_at"
    t.datetime "refreshed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "moxfield_id"], name: "index_decks_on_user_id_and_moxfield_id", unique: true
    t.index ["user_id"], name: "index_decks_on_user_id"
  end

  create_table "elo_ratings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "player_id", null: false
    t.integer "season"
    t.decimal "rating", precision: 8, scale: 2, default: "1500.0", null: false
    t.decimal "previous_rating", precision: 8, scale: 2, default: "1500.0", null: false
    t.decimal "peak", precision: 8, scale: 2, default: "1500.0", null: false
    t.integer "games", default: 0, null: false
    t.integer "wins", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "play", default: "multiplayer", null: false
    t.integer "previous_games", default: 0, null: false
    t.index ["player_id", "season", "play"], name: "index_elo_ratings_on_player_id_and_season_and_play", unique: true, nulls_not_distinct: true
  end

  create_table "error_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "fingerprint", null: false
    t.string "error_class"
    t.text "message"
    t.text "backtrace"
    t.string "path"
    t.string "request_id"
    t.uuid "user_id"
    t.string "source"
    t.datetime "resolved_at"
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_error_events_on_created_at"
    t.index ["fingerprint"], name: "index_error_events_on_fingerprint"
  end

  create_table "euro_articles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "title", null: false
    t.string "slug", null: false
    t.text "body", null: false
    t.string "state", default: "draft", null: false
    t.datetime "published_at"
    t.uuid "author_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "submitted_at"
    t.index ["author_id"], name: "index_euro_articles_on_author_id"
    t.index ["slug"], name: "index_euro_articles_on_slug", unique: true
    t.index ["state", "published_at"], name: "index_euro_articles_on_state_and_published_at"
  end

  create_table "euro_championships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "season"
    t.string "city"
    t.string "country", limit: 2
    t.string "venue"
    t.text "address"
    t.decimal "latitude", precision: 9, scale: 6
    t.decimal "longitude", precision: 9, scale: 6
    t.date "starts_on"
    t.date "ends_on"
    t.integer "seats", default: 0, null: false
    t.text "how_to_qualify"
    t.text "about"
    t.jsonb "schedule", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "discord_url"
  end

  create_table "euro_country_pools", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "country", limit: 2, null: false
    t.integer "tickets", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["country"], name: "index_euro_country_pools_on_country", unique: true
  end

  create_table "euro_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "role_id", null: false
    t.string "country", limit: 2, null: false
    t.integer "tickets_asked", null: false
    t.integer "tickets", null: false
    t.string "state", null: false
    t.datetime "state_since", null: false
    t.uuid "decided_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["decided_by_id"], name: "index_euro_events_on_decided_by_id"
    t.index ["event_id"], name: "index_euro_events_on_event_id"
    t.index ["event_id"], name: "index_euro_events_one_live_per_event", unique: true, where: "((state)::text = ANY (ARRAY[('with_country'::character varying)::text, ('with_final'::character varying)::text, ('accepted'::character varying)::text, ('sent_back'::character varying)::text]))"
    t.index ["role_id"], name: "index_euro_events_on_role_id"
    t.index ["state", "state_since"], name: "index_euro_events_on_state_and_state_since"
  end

  create_table "euro_messages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "subject_type", null: false
    t.uuid "subject_id", null: false
    t.uuid "author_id"
    t.string "role_kind", null: false
    t.string "role_place"
    t.string "kind", null: false
    t.text "body"
    t.datetime "created_at", null: false
    t.index ["author_id"], name: "index_euro_messages_on_author_id"
    t.index ["subject_type", "subject_id"], name: "index_euro_messages_on_subject"
  end

  create_table "euro_roles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "role", null: false
    t.string "country", limit: 2
    t.string "region"
    t.uuid "event_organizer_id"
    t.uuid "parent_id"
    t.integer "tickets", default: 0, null: false
    t.uuid "added_by_id"
    t.datetime "removed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["added_by_id"], name: "index_euro_roles_on_added_by_id"
    t.index ["country"], name: "index_euro_roles_one_country_to", unique: true, where: "((removed_at IS NULL) AND ((role)::text = 'country_to'::text))"
    t.index ["event_organizer_id"], name: "index_euro_roles_on_event_organizer_id"
    t.index ["parent_id"], name: "index_euro_roles_on_parent_id"
    t.index ["user_id", "role", "country"], name: "index_euro_roles_one_per_user_and_country", unique: true, where: "((removed_at IS NULL) AND (country IS NOT NULL))"
    t.index ["user_id", "role"], name: "index_euro_roles_one_final_per_user", unique: true, where: "((removed_at IS NULL) AND ((role)::text = 'final_to'::text))"
    t.index ["user_id"], name: "index_euro_roles_on_user_id"
  end

  create_table "euro_ticket_changes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "ticket_id", null: false
    t.uuid "role_id", null: false
    t.string "kind", null: false
    t.uuid "new_participant_id"
    t.uuid "new_ticket_id"
    t.string "state", null: false
    t.datetime "state_since", null: false
    t.uuid "decided_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["decided_by_id"], name: "index_euro_ticket_changes_on_decided_by_id"
    t.index ["new_participant_id"], name: "index_euro_ticket_changes_on_new_participant_id"
    t.index ["new_ticket_id"], name: "index_euro_ticket_changes_on_new_ticket_id"
    t.index ["role_id"], name: "index_euro_ticket_changes_on_role_id"
    t.index ["state", "state_since"], name: "index_euro_ticket_changes_on_state_and_state_since"
    t.index ["ticket_id"], name: "index_euro_ticket_changes_on_ticket_id"
    t.index ["ticket_id"], name: "index_euro_ticket_changes_one_open_per_ticket", unique: true, where: "((state)::text = ANY (ARRAY[('with_country'::character varying)::text, ('with_final'::character varying)::text]))"
  end

  create_table "euro_ticket_requests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "euro_event_id", null: false
    t.uuid "role_id", null: false
    t.integer "amount_asked", null: false
    t.integer "amount", null: false
    t.string "state", null: false
    t.datetime "state_since", null: false
    t.uuid "decided_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["decided_by_id"], name: "index_euro_ticket_requests_on_decided_by_id"
    t.index ["euro_event_id"], name: "index_euro_ticket_requests_on_euro_event_id"
    t.index ["euro_event_id"], name: "index_euro_ticket_requests_one_open_per_event", unique: true, where: "((state)::text = ANY (ARRAY[('with_country'::character varying)::text, ('with_final'::character varying)::text]))"
    t.index ["role_id"], name: "index_euro_ticket_requests_on_role_id"
    t.index ["state", "state_since"], name: "index_euro_ticket_requests_on_state_and_state_since"
  end

  create_table "euro_tickets", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "euro_event_id", null: false
    t.uuid "player_id", null: false
    t.uuid "event_participant_id"
    t.string "state", null: false
    t.uuid "given_by_id"
    t.uuid "approved_by_id"
    t.datetime "approved_at"
    t.uuid "paid_by_id"
    t.datetime "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["approved_by_id"], name: "index_euro_tickets_on_approved_by_id"
    t.index ["euro_event_id"], name: "index_euro_tickets_on_euro_event_id"
    t.index ["event_participant_id"], name: "index_euro_tickets_on_event_participant_id"
    t.index ["given_by_id"], name: "index_euro_tickets_on_given_by_id"
    t.index ["paid_by_id"], name: "index_euro_tickets_on_paid_by_id"
    t.index ["player_id"], name: "index_euro_tickets_on_player_id"
    t.index ["player_id"], name: "index_euro_tickets_one_live_per_player", unique: true, where: "((state)::text = ANY (ARRAY[('given'::character varying)::text, ('approved'::character varying)::text]))"
    t.index ["state", "approved_at"], name: "index_euro_tickets_on_state_and_approved_at"
  end

  create_table "event_collaborations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "event_organizer_id", null: false
    t.uuid "invited_by_id"
    t.uuid "event_staff_id"
    t.string "state", default: "pending", null: false
    t.boolean "give_access", default: true, null: false
    t.datetime "responded_at"
    t.datetime "ended_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "event_organizer_id"], name: "index_event_collaborations_on_event_id_and_event_organizer_id", unique: true
    t.index ["event_organizer_id"], name: "index_event_collaborations_on_event_organizer_id"
    t.index ["event_staff_id"], name: "index_event_collaborations_on_event_staff_id"
    t.index ["invited_by_id"], name: "index_event_collaborations_on_invited_by_id"
  end

  create_table "event_invitations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id", null: false
    t.uuid "invited_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "declined_at"
    t.boolean "from_community", default: false, null: false
    t.index ["event_id", "user_id"], name: "index_event_invitations_on_event_id_and_user_id", unique: true
    t.index ["invited_by_id"], name: "index_event_invitations_on_invited_by_id"
    t.index ["user_id"], name: "index_event_invitations_on_user_id"
  end

  create_table "event_messages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id", null: false
    t.string "body", limit: 300, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "to_staff", default: false, null: false
    t.index ["event_id"], name: "index_event_messages_on_event_id"
    t.index ["user_id"], name: "index_event_messages_on_user_id"
  end

  create_table "event_old_slugs", force: :cascade do |t|
    t.uuid "event_id", null: false
    t.string "slug", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_event_old_slugs_on_event_id"
    t.index ["slug"], name: "index_event_old_slugs_on_slug", unique: true
  end

  create_table "event_organizers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "default_currency", default: 0
    t.text "description"
    t.string "location"
    t.jsonb "links", default: {}, null: false
    t.datetime "suspended_at"
    t.string "name"
    t.boolean "listed", default: true, null: false
    t.datetime "stream_kit_asked_at"
    t.datetime "stream_kit_declined_at"
    t.boolean "hidden_by_admin", default: false, null: false
    t.datetime "api_asked_at"
    t.datetime "api_declined_at"
    t.string "api_ask_site"
    t.text "api_ask_text"
    t.index ["user_id"], name: "index_event_organizers_on_user_id"
  end

  create_table "event_participants", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id"
    t.uuid "player_id"
    t.string "decklist"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "dropped", default: false
    t.boolean "paid", default: false, null: false
    t.boolean "checked_in", default: false, null: false
    t.integer "fixed_pod"
    t.integer "final_position"
    t.decimal "league_score", precision: 10, scale: 2, default: "1000.0"
    t.boolean "waitlisted", default: false, null: false
    t.integer "waitlist_position"
    t.datetime "dropped_at"
    t.string "drop_reason"
    t.datetime "checked_in_at"
    t.string "waitlist_invite"
    t.integer "fixed_table"
    t.string "commander", limit: 120
    t.jsonb "deck_snapshot"
    t.datetime "deck_snapshot_at"
    t.uuid "deck_id"
    t.datetime "suspended_until"
    t.string "suspension_reason", limit: 300
    t.boolean "left_waitlist", default: false, null: false
    t.boolean "added_by_organizer", default: false, null: false
    t.boolean "added_by_email", default: false, null: false
    t.index ["deck_id"], name: "index_event_participants_on_deck_id"
    t.index ["event_id", "fixed_table"], name: "index_event_participants_on_event_id_and_fixed_table", unique: true, where: "(fixed_table IS NOT NULL)"
    t.index ["event_id", "player_id"], name: "index_event_participants_on_event_id_and_player_id", unique: true, where: "(player_id IS NOT NULL)"
    t.index ["event_id"], name: "index_event_participants_on_event_id"
    t.index ["player_id"], name: "index_event_participants_on_player_id"
  end

  create_table "event_staff", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id", null: false
    t.string "role", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "head_judge", default: false, null: false
    t.boolean "by_name", default: false, null: false
    t.index ["event_id", "user_id"], name: "index_event_staff_on_event_id_and_user_id", unique: true
    t.index ["event_id"], name: "index_event_staff_on_event_id"
    t.index ["event_id"], name: "index_event_staff_one_head_judge", unique: true, where: "head_judge"
    t.index ["user_id"], name: "index_event_staff_on_user_id"
  end

  create_table "events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "slug", null: false
    t.string "name", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "state", default: 0, null: false
    t.integer "rounds_count", default: 0, null: false
    t.integer "event_participants_count", default: 0, null: false
    t.uuid "event_organizer_id"
    t.datetime "start_time"
    t.datetime "end_time"
    t.int4range "participants_range"
    t.text "prizes"
    t.text "address"
    t.text "schedule"
    t.text "rules"
    t.decimal "price"
    t.integer "currency"
    t.geography "location", limit: {srid: 4326, type: "st_point", geographic: true}
    t.datetime "location_looked_at"
    t.string "type", default: "Tournament", null: false
    t.integer "play_mode", default: 0, null: false
    t.uuid "circuit_id"
    t.decimal "wager_percentage", precision: 5, scale: 2
    t.integer "points_win", default: 7, null: false
    t.integer "points_draw", default: 1, null: false
    t.integer "points_loss", default: 0, null: false
    t.integer "points_bye", default: 7, null: false
    t.integer "swiss_rounds_count"
    t.integer "top_cut_size"
    t.integer "round_minutes", default: 80, null: false
    t.integer "top_cut_round_minutes", default: 150, null: false
    t.integer "seed"
    t.boolean "self_report_enabled", default: true, null: false
    t.string "result_confirmation", default: "none", null: false
    t.integer "confirmation_timeout_minutes", default: 5, null: false
    t.boolean "waitlist_enabled", default: false, null: false
    t.boolean "show_commanders_in_standings", default: false, null: false
    t.string "top_cut_timeout_rule", default: "highest_seed_advances", null: false
    t.boolean "show_decklists", default: false, null: false
    t.string "format", default: "multiplayer", null: false
    t.integer "match_games", default: 3, null: false
    t.boolean "featured", default: false, null: false
    t.boolean "featured_requested", default: false, null: false
    t.string "pairing_mode", default: "swiss", null: false
    t.string "uneven_field", default: "pods_of_three", null: false
    t.string "country", limit: 2
    t.string "tier", default: "none", null: false
    t.boolean "show_beaten_in_standings", default: false, null: false
    t.boolean "show_unique_in_standings", default: false, null: false
    t.boolean "hide_standings_until_finished", default: false, null: false
    t.string "game_format", default: "commander", null: false
    t.boolean "decklist_required", default: false, null: false
    t.boolean "self_check_in_enabled", default: true, null: false
    t.integer "check_in_opens_hours_before", default: 3, null: false
    t.boolean "invitation_only", default: false, null: false
    t.integer "starting_points", default: 1000, null: false
    t.string "draw_rule", default: "split", null: false
    t.integer "min_games_for_cut", default: 10, null: false
    t.integer "max_games_per_week"
    t.integer "max_games_vs_same_opponent"
    t.boolean "date_tba", default: false, null: false
    t.boolean "split_final", default: false, null: false
    t.boolean "judge_center_enabled", default: true, null: false
    t.boolean "live_counter_enabled", default: true, null: false
    t.boolean "pods_of_three", default: false, null: false
    t.string "decklist_rule", default: "player", null: false
    t.string "registration_mode", default: "site", null: false
    t.boolean "metagame_excluded", default: false, null: false
    t.integer "road_ticket_count"
    t.boolean "road_excluded", default: false, null: false
    t.datetime "road_due_at"
    t.datetime "road_notified_at"
    t.datetime "road_auto_given_at"
    t.uuid "road_passed_over_ids", default: [], null: false, array: true
    t.boolean "online", default: false, null: false
    t.string "discord_invite_url"
    t.datetime "registration_opens_at"
    t.boolean "unlisted", default: false, null: false
    t.string "player_names", default: "name", null: false
    t.datetime "followers_told_at"
    t.string "time_zone", default: "Europe/Lisbon", null: false
    t.boolean "payment_on_site", default: false, null: false
    t.boolean "no_internet_held", default: false, null: false
    t.boolean "hidden_by_admin", default: false, null: false
    t.boolean "show_penalty_history", default: false, null: false
    t.uuid "circuit_told_id"
    t.boolean "accepting_judges", default: false, null: false
    t.integer "judges_wanted"
    t.string "judges_offer", limit: 300
    t.boolean "proxy_friendly", default: false, null: false
    t.string "proxies", default: "full", null: false
    t.string "proxy_policy", limit: 500
    t.boolean "hide_finished_tables", default: false, null: false
    t.index ["circuit_id"], name: "index_events_on_circuit_id"
    t.index ["event_organizer_id"], name: "index_events_on_event_organizer_id"
    t.index ["featured"], name: "index_events_on_featured"
    t.index ["location"], name: "index_events_on_location", using: :gist
    t.index ["road_ticket_count"], name: "index_events_on_road_ticket_count", where: "(road_ticket_count IS NOT NULL)"
    t.index ["slug"], name: "index_events_on_slug", unique: true
  end

  create_table "follows", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "follower_id", null: false
    t.uuid "followed_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["followed_id"], name: "index_follows_on_followed_id"
    t.index ["follower_id", "followed_id"], name: "index_follows_on_follower_id_and_followed_id", unique: true
    t.index ["follower_id"], name: "index_follows_on_follower_id"
  end

  create_table "identities", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "provider", null: false
    t.string "uid", null: false
    t.string "email"
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "name_checked_at"
    t.index ["provider", "uid"], name: "index_identities_on_provider_and_uid", unique: true
    t.index ["user_id"], name: "index_identities_on_user_id"
  end

  create_table "infractions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "player_id"
    t.uuid "event_id"
    t.uuid "pod_id"
    t.integer "kind", default: 200, null: false
    t.integer "category", default: 205, null: false
    t.integer "penalty", default: 0, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "given_by_user_id"
    t.index ["event_id"], name: "index_infractions_on_event_id"
    t.index ["given_by_user_id"], name: "index_infractions_on_given_by_user_id"
    t.index ["player_id"], name: "index_infractions_on_player_id"
    t.index ["pod_id"], name: "index_infractions_on_pod_id"
  end

  create_table "judge_applications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id", null: false
    t.uuid "decided_by_id"
    t.string "state", default: "pending", null: false
    t.string "message", limit: 300
    t.datetime "decided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["decided_by_id"], name: "index_judge_applications_on_decided_by_id"
    t.index ["event_id", "user_id"], name: "index_judge_applications_on_event_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_judge_applications_on_user_id"
  end

  create_table "judge_call_mutes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "user_id"], name: "index_judge_call_mutes_on_event_id_and_user_id", unique: true
    t.index ["event_id"], name: "index_judge_call_mutes_on_event_id"
    t.index ["user_id"], name: "index_judge_call_mutes_on_user_id"
  end

  create_table "judge_calls", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "pod_id"
    t.uuid "event_participant_id"
    t.text "reason"
    t.string "status", default: "open", null: false
    t.uuid "acknowledged_by_user_id"
    t.datetime "acknowledged_at"
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "timer_started_at"
    t.datetime "timer_stopped_at"
    t.integer "time_given"
    t.jsonb "details", default: [], null: false
    t.uuid "asked_by_user_id"
    t.datetime "asked_at"
    t.string "ruling", limit: 300
    t.boolean "appeal", default: false, null: false
    t.string "ruling_outcome"
    t.index ["event_id", "status"], name: "index_judge_calls_on_event_id_and_status"
    t.index ["pod_id"], name: "index_judge_calls_on_pod_id"
    t.index ["pod_id"], name: "index_judge_calls_one_open_per_pod", unique: true, where: "(((status)::text = 'open'::text) AND (pod_id IS NOT NULL))"
  end

  create_table "judge_marks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "pod_id", null: false
    t.uuid "user_id"
    t.string "kind", null: false
    t.string "reason", limit: 30
    t.datetime "ended_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "user_id"], name: "index_judge_marks_one_watch_per_judge", unique: true, where: "(((kind)::text = 'watching'::text) AND (ended_at IS NULL))"
    t.index ["pod_id"], name: "index_judge_marks_on_pod_id"
    t.index ["pod_id"], name: "index_judge_marks_one_nobody_per_pod", unique: true, where: "(((kind)::text = 'nobody'::text) AND (ended_at IS NULL))"
    t.index ["user_id"], name: "index_judge_marks_on_user_id"
  end

  create_table "judge_notes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id"
    t.uuid "event_participant_id"
    t.uuid "pod_id"
    t.integer "round_number"
    t.integer "table_number"
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "created_at"], name: "index_judge_notes_on_event_id_and_created_at"
    t.index ["event_participant_id"], name: "index_judge_notes_on_event_participant_id"
    t.index ["pod_id"], name: "index_judge_notes_on_pod_id"
    t.index ["user_id"], name: "index_judge_notes_on_user_id"
  end

  create_table "judge_requests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "kind", null: false
    t.string "programme"
    t.string "level"
    t.string "credential"
    t.text "experience", null: false
    t.string "reference"
    t.string "country", limit: 2
    t.string "languages"
    t.boolean "accepted_conduct", default: false, null: false
    t.datetime "approved_at"
    t.datetime "declined_at"
    t.datetime "revoked_at"
    t.uuid "decided_by_id"
    t.string "decline_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["decided_by_id"], name: "index_judge_requests_on_decided_by_id"
    t.index ["user_id"], name: "index_judge_requests_on_user_id"
    t.index ["user_id"], name: "index_judge_requests_one_pending", unique: true, where: "((approved_at IS NULL) AND (declined_at IS NULL))"
  end

  create_table "league_discord_links", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "league_id", null: false
    t.string "guild_id", null: false
    t.string "guild_name"
    t.string "channel_id"
    t.string "channel_name"
    t.string "player_role_ids", default: [], null: false, array: true
    t.string "staff_role_id"
    t.string "standings_post", default: "after_game", null: false
    t.boolean "convoke", default: true, null: false
    t.string "language", default: "en", null: false
    t.string "invite_url"
    t.uuid "connected_by_id"
    t.datetime "connected_at", null: false
    t.datetime "disconnected_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["connected_by_id"], name: "index_league_discord_links_on_connected_by_id"
    t.index ["guild_id", "channel_id"], name: "index_league_discord_links_on_channel_in_use", unique: true, where: "((disconnected_at IS NULL) AND (channel_id IS NOT NULL))"
    t.index ["league_id"], name: "index_league_discord_links_on_league_id", unique: true
  end

  create_table "league_table_seats", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "league_table_id", null: false
    t.uuid "event_participant_id", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_participant_id"], name: "index_league_table_seats_one_active", unique: true, where: "active"
    t.index ["league_table_id", "event_participant_id"], name: "idx_on_league_table_id_event_participant_id_d33aca4c73", unique: true
  end

  create_table "league_tables", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "opener_id", null: false
    t.string "state", default: "waiting", null: false
    t.uuid "pod_id"
    t.datetime "filled_at"
    t.datetime "stale_notified_at"
    t.text "cancel_reason"
    t.uuid "cancel_requested_by_id"
    t.datetime "cancel_requested_at"
    t.string "cancel_state"
    t.uuid "cancel_decided_by_id"
    t.datetime "cancel_decided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "correction_reason"
    t.uuid "correction_requested_by_id"
    t.datetime "correction_requested_at"
    t.string "correction_state"
    t.uuid "correction_decided_by_id"
    t.datetime "correction_decided_at"
    t.string "discord_message_id"
    t.string "discord_channel_id"
    t.string "game_url"
    t.string "game_password"
    t.string "game_link_source"
    t.datetime "discord_called_at"
    t.index ["cancel_decided_by_id"], name: "index_league_tables_on_cancel_decided_by_id"
    t.index ["cancel_requested_by_id"], name: "index_league_tables_on_cancel_requested_by_id"
    t.index ["correction_decided_by_id"], name: "index_league_tables_on_correction_decided_by_id"
    t.index ["correction_requested_by_id"], name: "index_league_tables_on_correction_requested_by_id"
    t.index ["event_id", "state"], name: "index_league_tables_on_event_id_and_state"
    t.index ["opener_id"], name: "index_league_tables_on_opener_id"
    t.index ["pod_id"], name: "index_league_tables_on_pod_id"
  end

  create_table "no_internet_holds", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id"
    t.uuid "released_by_id"
    t.uuid "laptop"
    t.integer "number", null: false
    t.datetime "taken_at", null: false
    t.datetime "last_seen_at", null: false
    t.datetime "released_at"
    t.string "release_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "number"], name: "index_no_internet_holds_on_event_id_and_number", unique: true
    t.index ["event_id"], name: "index_no_internet_holds_one_open_per_event", unique: true, where: "(released_at IS NULL)"
    t.index ["released_by_id"], name: "index_no_internet_holds_on_released_by_id"
    t.index ["user_id"], name: "index_no_internet_holds_on_user_id"
  end

  create_table "no_internet_updates", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "user_id"
    t.uuid "log_id", null: false
    t.integer "actions_count", null: false
    t.string "digest", null: false
    t.string "state", null: false
    t.datetime "queued_at"
    t.datetime "applied_at"
    t.string "site_fingerprint"
    t.json "log", null: false
    t.json "played", null: false
    t.json "report", default: {}, null: false
    t.json "site_before"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "log_id", "actions_count", "digest"], name: "index_no_internet_updates_on_event_and_log", unique: true
    t.index ["updated_at"], name: "index_no_internet_updates_on_updated_at"
    t.index ["user_id"], name: "index_no_internet_updates_on_user_id"
  end

  create_table "notifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "kind", null: false
    t.string "subject_type"
    t.uuid "subject_id"
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["subject_type", "subject_id"], name: "index_notifications_on_subject"
    t.index ["user_id", "read_at"], name: "index_notifications_on_user_id_and_read_at"
  end

  create_table "players", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id"
    t.string "key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "wizards_email"
    t.string "guest_name"
    t.index ["key"], name: "index_players_on_key", unique: true
    t.index ["user_id"], name: "index_players_on_user_id"
  end

  create_table "pods", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "round_id"
    t.integer "number", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "size", default: 4
    t.integer "extra_time", default: 0, null: false
    t.jsonb "pending_result"
    t.uuid "reported_by_participant_id"
    t.datetime "reported_at"
    t.jsonb "confirmations", default: {}, null: false
    t.boolean "disputed", default: false, null: false
    t.datetime "review_requested_at"
    t.datetime "clock_started_at"
    t.index ["number", "round_id"], name: "index_pods_on_number_and_round_id", unique: true
    t.index ["round_id"], name: "index_pods_on_round_id"
  end

  create_table "post_likes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "post_id", null: false
    t.uuid "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id", "user_id"], name: "index_post_likes_on_post_id_and_user_id", unique: true
    t.index ["post_id"], name: "index_post_likes_on_post_id"
    t.index ["user_id"], name: "index_post_likes_on_user_id"
  end

  create_table "post_reports", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "post_id", null: false
    t.uuid "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id", "user_id"], name: "index_post_reports_on_post_id_and_user_id", unique: true
    t.index ["post_id"], name: "index_post_reports_on_post_id"
    t.index ["user_id"], name: "index_post_reports_on_user_id"
  end

  create_table "posts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "event_id"
    t.string "kind", default: "report", null: false
    t.text "body", null: false
    t.integer "likes_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hidden", default: false, null: false
    t.integer "reports_count", default: 0, null: false
    t.index ["created_at"], name: "index_posts_on_created_at"
    t.index ["event_id"], name: "index_posts_on_event_id"
    t.index ["reports_count"], name: "index_posts_on_reports_count", where: "(reports_count > 0)"
    t.index ["user_id"], name: "index_posts_on_user_id"
  end

  create_table "push_subscriptions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "endpoint", null: false
    t.string "p256dh", null: false
    t.string "auth", null: false
    t.string "locale", default: "en", null: false
    t.string "device"
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["user_id"], name: "index_push_subscriptions_on_user_id"
  end

  create_table "ranking_contributions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "player_id", null: false
    t.uuid "event_id", null: false
    t.integer "season", null: false
    t.string "country", limit: 2
    t.string "team"
    t.uuid "event_organizer_id"
    t.string "format", null: false
    t.integer "field", null: false
    t.integer "wins", default: 0, null: false
    t.integer "draws", default: 0, null: false
    t.integer "losses", default: 0, null: false
    t.integer "byes", default: 0, null: false
    t.boolean "made_cut", default: false, null: false
    t.boolean "top4", default: false, null: false
    t.boolean "won", default: false, null: false
    t.decimal "points", precision: 8, scale: 2, default: "0.0", null: false
    t.decimal "invitational_points", precision: 8, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["country"], name: "index_ranking_contributions_on_country"
    t.index ["event_id"], name: "index_ranking_contributions_on_event_id"
    t.index ["event_organizer_id"], name: "index_ranking_contributions_on_event_organizer_id"
    t.index ["player_id", "event_id"], name: "index_ranking_contributions_on_player_id_and_event_id", unique: true
    t.index ["season"], name: "index_ranking_contributions_on_season"
    t.index ["team"], name: "index_ranking_contributions_on_team"
  end

  create_table "results", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "round_id"
    t.uuid "event_participant_id"
    t.string "type", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "superseded_by_id"
    t.uuid "recorded_by_user_id"
    t.integer "games_won", default: 0, null: false
    t.integer "games_lost", default: 0, null: false
    t.integer "games_drawn", default: 0, null: false
    t.index ["event_participant_id", "round_id"], name: "index_results_current_on_participant_and_round", unique: true, where: "(superseded_by_id IS NULL)"
    t.index ["event_participant_id"], name: "index_results_on_event_participant_id"
    t.index ["recorded_by_user_id"], name: "index_results_on_recorded_by_user_id"
    t.index ["round_id"], name: "index_results_on_round_id"
    t.index ["superseded_by_id"], name: "index_results_on_superseded_by_id"
  end

  create_table "road_tickets", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.uuid "event_participant_id", null: false
    t.integer "number", null: false
    t.uuid "given_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "event_participant_id"], name: "index_road_tickets_on_event_id_and_event_participant_id", unique: true
    t.index ["event_id", "number"], name: "index_road_tickets_on_event_id_and_number", unique: true
    t.index ["event_participant_id"], name: "index_road_tickets_on_event_participant_id"
    t.index ["given_by_id"], name: "index_road_tickets_on_given_by_id"
  end

  create_table "rooms", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id"
    t.text "name"
    t.int4range "pod_range"
    t.integer "pods_per_row"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_rooms_on_event_id"
  end

  create_table "rounds", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id"
    t.integer "number", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "started_at"
    t.string "type", default: "SwissRound"
    t.datetime "finished_at"
    t.boolean "published", default: false, null: false
    t.boolean "is_play_round", default: false, null: false
    t.boolean "is_finals_round", default: false, null: false
    t.index ["event_id"], name: "index_rounds_on_event_id"
  end

  create_table "saved_circuits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "circuit_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["circuit_id"], name: "index_saved_circuits_on_circuit_id"
    t.index ["user_id", "circuit_id"], name: "index_saved_circuits_on_user_id_and_circuit_id", unique: true
  end

  create_table "saved_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "event_id", null: false
    t.string "notified", default: [], null: false, array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_saved_events_on_event_id"
    t.index ["user_id", "event_id"], name: "index_saved_events_on_user_id_and_event_id", unique: true
  end

  create_table "seatings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "pod_id"
    t.uuid "event_participant_id"
    t.integer "order", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "assigned_by", default: "fair", null: false
    t.integer "cost"
    t.index ["event_participant_id"], name: "index_seatings_on_event_participant_id"
    t.index ["pod_id"], name: "index_seatings_on_pod_id"
  end

  create_table "sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "site_settings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.string "value"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_site_settings_on_key", unique: true
  end

  create_table "standings_snapshots", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.integer "round_number", null: false
    t.uuid "event_participant_id", null: false
    t.integer "rank", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "round_number", "event_participant_id"], name: "index_standings_snapshots_unique", unique: true
    t.index ["event_participant_id"], name: "index_standings_snapshots_on_event_participant_id"
  end

  create_table "stream_kit_brands", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "kit_id", null: false
    t.uuid "event_id"
    t.string "name"
    t.string "colour"
    t.string "link"
    t.string "starting_text"
    t.string "break_text"
    t.string "end_text"
    t.string "language"
    t.boolean "show_commanders"
    t.boolean "show_flags"
    t.boolean "show_photos"
    t.boolean "show_standing"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_stream_kit_brands_on_event_id"
    t.index ["kit_id", "event_id"], name: "index_stream_kit_brands_on_kit_id_and_event_id", unique: true, nulls_not_distinct: true
    t.index ["kit_id"], name: "index_stream_kit_brands_on_kit_id"
  end

  create_table "stream_kit_docks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "kit_id"
    t.string "token_digest", null: false
    t.string "name"
    t.datetime "last_seen_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kit_id"], name: "index_stream_kit_docks_on_kit_id"
    t.index ["token_digest"], name: "index_stream_kit_docks_on_token_digest", unique: true
    t.index ["user_id"], name: "index_stream_kit_docks_on_user_id"
  end

  create_table "stream_kit_kits", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "event_organizer_id", null: false
    t.uuid "granted_by_id"
    t.date "ends_on"
    t.datetime "revoked_at"
    t.string "overlay_key", null: false
    t.uuid "event_id"
    t.boolean "practice", default: false, null: false
    t.jsonb "state", default: {}, null: false
    t.jsonb "history", default: [], null: false
    t.integer "version", default: 0, null: false
    t.jsonb "obs", default: {}, null: false
    t.datetime "obs_seen_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_stream_kit_kits_on_event_id"
    t.index ["event_organizer_id"], name: "index_stream_kit_kits_on_event_organizer_id", unique: true
    t.index ["granted_by_id"], name: "index_stream_kit_kits_on_granted_by_id"
  end

  create_table "stream_kit_pairings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "secret_digest", null: false
    t.string "code_digest", null: false
    t.string "device"
    t.uuid "user_id"
    t.datetime "answered_at"
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code_digest"], name: "index_stream_kit_pairings_on_code_digest", unique: true
    t.index ["secret_digest"], name: "index_stream_kit_pairings_on_secret_digest", unique: true
    t.index ["user_id"], name: "index_stream_kit_pairings_on_user_id"
  end

  create_table "stream_kit_reports", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "kit_id", null: false
    t.uuid "user_id"
    t.uuid "event_id"
    t.string "kind", null: false
    t.text "body"
    t.jsonb "context", default: {}, null: false
    t.datetime "solved_at"
    t.uuid "solved_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_stream_kit_reports_open", where: "(solved_at IS NULL)"
    t.index ["event_id"], name: "index_stream_kit_reports_on_event_id"
    t.index ["kit_id"], name: "index_stream_kit_reports_on_kit_id"
    t.index ["solved_by_id"], name: "index_stream_kit_reports_on_solved_by_id"
    t.index ["user_id"], name: "index_stream_kit_reports_on_user_id"
  end

  create_table "stream_kit_sponsors", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "kit_id", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kit_id"], name: "index_stream_kit_sponsors_on_kit_id"
  end

  create_table "team_memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "team_id", null: false
    t.uuid "user_id", null: false
    t.string "status", default: "accepted", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["team_id", "user_id"], name: "index_team_memberships_on_team_id_and_user_id", unique: true
    t.index ["team_id"], name: "index_team_memberships_on_team_id"
    t.index ["user_id"], name: "index_team_memberships_on_user_id"
  end

  create_table "teams", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.uuid "owner_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "slug", null: false
    t.string "location"
    t.text "description"
    t.jsonb "links", default: {}, null: false
    t.index "lower((name)::text)", name: "index_teams_on_lower_name", unique: true
    t.index ["owner_id"], name: "index_teams_on_owner_id"
    t.index ["slug"], name: "index_teams_on_slug", unique: true
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.string "handle"
    t.string "country", limit: 2
    t.text "bio"
    t.string "visibility", default: "public", null: false
    t.datetime "anonymized_at"
    t.boolean "password_set", default: true, null: false
    t.boolean "admin", default: false, null: false
    t.string "team"
    t.string "feed_scope", default: "everyone", null: false
    t.datetime "confirmed_at", default: -> { "CURRENT_TIMESTAMP" }
    t.string "unconfirmed_email"
    t.datetime "blocked_at"
    t.uuid "organizes_as_id"
    t.boolean "show_results", default: true, null: false
    t.datetime "judge_since"
    t.boolean "judge_first", default: false, null: false
    t.string "judge_kind"
    t.string "judge_programme"
    t.string "judge_level"
    t.string "judge_country", limit: 2
    t.string "judge_languages"
    t.datetime "judge_verified_at"
    t.boolean "judge_public", default: false, null: false
    t.boolean "judge_available", default: true, null: false
    t.boolean "share_decklists", default: true, null: false
    t.boolean "organizer_alerts", default: true, null: false
    t.string "organizer_alerts_off", default: [], null: false, array: true
    t.string "pronouns"
    t.jsonb "banner_position"
    t.boolean "show_team", default: true, null: false
    t.jsonb "links", default: {}, null: false
    t.virtual "search_text", type: :string, as: "translate(lower(regexp_replace(NORMALIZE((((name)::text || ' '::text) || (COALESCE(handle, ''::character varying))::text), NFD), '[\\u0300-\\u036f]'::text, ''::text, 'g'::text)), 'øłđðħıØŁĐÐĦ'::text, 'olddhiolddh'::text)", stored: true
    t.boolean "organizer_messages", default: true, null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
    t.index ["handle"], name: "index_users_on_handle", unique: true
    t.index ["organizes_as_id"], name: "index_users_on_organizes_as_id"
    t.index ["search_text"], name: "index_users_on_search_text", opclass: :gin_trgm_ops, using: :gin
  end

  create_table "waitlist_signups", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.datetime "created_at", null: false
    t.datetime "approved_at"
    t.uuid "approved_by_id"
    t.datetime "declined_at"
    t.string "kind"
    t.string "events_per_month"
    t.string "players_per_event"
    t.text "description"
    t.index ["approved_by_id"], name: "index_waitlist_signups_on_approved_by_id"
    t.index ["email"], name: "index_waitlist_signups_on_email", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "activity_dismissals", "users", on_delete: :cascade
  add_foreign_key "announcements", "users", column: "recipient_id", on_delete: :cascade
  add_foreign_key "announcements", "users", column: "sent_by_id", on_delete: :nullify
  add_foreign_key "api_key_uses", "api_keys", on_delete: :cascade
  add_foreign_key "api_keys", "event_organizers", on_delete: :cascade
  add_foreign_key "api_keys", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "audit_events", "events", on_delete: :nullify
  add_foreign_key "audit_events", "users", column: "actor_user_id", on_delete: :nullify
  add_foreign_key "cedhpt_links", "users"
  add_foreign_key "circuit_final_removals", "circuits", on_delete: :cascade
  add_foreign_key "circuit_final_removals", "players", on_delete: :cascade
  add_foreign_key "circuit_final_removals", "users", column: "removed_by_id", on_delete: :nullify
  add_foreign_key "circuit_requests", "circuits"
  add_foreign_key "circuit_requests", "events"
  add_foreign_key "circuit_requests", "users", column: "decided_by_id"
  add_foreign_key "circuit_requests", "users", column: "requested_by_id"
  add_foreign_key "circuit_standings", "circuits"
  add_foreign_key "circuit_standings", "players"
  add_foreign_key "circuits", "event_organizers"
  add_foreign_key "circuits", "events", column: "final_event_id", on_delete: :nullify
  add_foreign_key "community_messages", "event_organizers", on_delete: :cascade
  add_foreign_key "community_messages", "users", on_delete: :nullify
  add_foreign_key "deck_checks", "event_participants", on_delete: :cascade
  add_foreign_key "deck_checks", "events", on_delete: :cascade
  add_foreign_key "deck_checks", "pods", on_delete: :nullify
  add_foreign_key "deck_checks", "users", on_delete: :nullify
  add_foreign_key "decks", "users", on_delete: :cascade
  add_foreign_key "elo_ratings", "players", on_delete: :cascade
  add_foreign_key "euro_articles", "users", column: "author_id", on_delete: :nullify
  add_foreign_key "euro_events", "euro_roles", column: "role_id"
  add_foreign_key "euro_events", "events", on_delete: :cascade
  add_foreign_key "euro_events", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "euro_messages", "users", column: "author_id", on_delete: :nullify
  add_foreign_key "euro_roles", "euro_roles", column: "parent_id"
  add_foreign_key "euro_roles", "event_organizers"
  add_foreign_key "euro_roles", "users"
  add_foreign_key "euro_roles", "users", column: "added_by_id"
  add_foreign_key "euro_ticket_changes", "euro_roles", column: "role_id"
  add_foreign_key "euro_ticket_changes", "euro_tickets", column: "new_ticket_id", on_delete: :nullify
  add_foreign_key "euro_ticket_changes", "euro_tickets", column: "ticket_id", on_delete: :cascade
  add_foreign_key "euro_ticket_changes", "event_participants", column: "new_participant_id", on_delete: :nullify
  add_foreign_key "euro_ticket_changes", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "euro_ticket_requests", "euro_events", on_delete: :cascade
  add_foreign_key "euro_ticket_requests", "euro_roles", column: "role_id"
  add_foreign_key "euro_ticket_requests", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "euro_tickets", "euro_events", on_delete: :cascade
  add_foreign_key "euro_tickets", "event_participants", on_delete: :nullify
  add_foreign_key "euro_tickets", "players", on_delete: :cascade
  add_foreign_key "euro_tickets", "users", column: "approved_by_id", on_delete: :nullify
  add_foreign_key "euro_tickets", "users", column: "given_by_id", on_delete: :nullify
  add_foreign_key "euro_tickets", "users", column: "paid_by_id", on_delete: :nullify
  add_foreign_key "event_collaborations", "event_organizers", on_delete: :cascade
  add_foreign_key "event_collaborations", "event_staff", on_delete: :nullify
  add_foreign_key "event_collaborations", "events", on_delete: :cascade
  add_foreign_key "event_collaborations", "users", column: "invited_by_id", on_delete: :nullify
  add_foreign_key "event_invitations", "events"
  add_foreign_key "event_invitations", "users"
  add_foreign_key "event_invitations", "users", column: "invited_by_id", on_delete: :nullify
  add_foreign_key "event_messages", "events"
  add_foreign_key "event_messages", "users"
  add_foreign_key "event_old_slugs", "events", on_delete: :cascade
  add_foreign_key "event_organizers", "users"
  add_foreign_key "event_participants", "decks", on_delete: :nullify
  add_foreign_key "event_participants", "events"
  add_foreign_key "event_participants", "players"
  add_foreign_key "event_staff", "events"
  add_foreign_key "event_staff", "users"
  add_foreign_key "events", "circuits"
  add_foreign_key "follows", "users", column: "followed_id"
  add_foreign_key "follows", "users", column: "follower_id"
  add_foreign_key "identities", "users"
  add_foreign_key "infractions", "events"
  add_foreign_key "infractions", "players"
  add_foreign_key "infractions", "pods"
  add_foreign_key "infractions", "users", column: "given_by_user_id", on_delete: :nullify
  add_foreign_key "judge_applications", "events", on_delete: :cascade
  add_foreign_key "judge_applications", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "judge_applications", "users", on_delete: :cascade
  add_foreign_key "judge_call_mutes", "events", on_delete: :cascade
  add_foreign_key "judge_call_mutes", "users", on_delete: :cascade
  add_foreign_key "judge_calls", "event_participants", on_delete: :nullify
  add_foreign_key "judge_calls", "events"
  add_foreign_key "judge_calls", "pods", on_delete: :nullify
  add_foreign_key "judge_calls", "users", column: "acknowledged_by_user_id", on_delete: :nullify
  add_foreign_key "judge_calls", "users", column: "asked_by_user_id", on_delete: :nullify
  add_foreign_key "judge_marks", "events", on_delete: :cascade
  add_foreign_key "judge_marks", "pods", on_delete: :cascade
  add_foreign_key "judge_marks", "users", on_delete: :nullify
  add_foreign_key "judge_notes", "event_participants", on_delete: :cascade
  add_foreign_key "judge_notes", "events", on_delete: :cascade
  add_foreign_key "judge_notes", "pods", on_delete: :nullify
  add_foreign_key "judge_notes", "users", on_delete: :nullify
  add_foreign_key "judge_requests", "users"
  add_foreign_key "judge_requests", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "league_discord_links", "events", column: "league_id", on_delete: :cascade
  add_foreign_key "league_discord_links", "users", column: "connected_by_id", on_delete: :nullify
  add_foreign_key "league_table_seats", "event_participants", on_delete: :cascade
  add_foreign_key "league_table_seats", "league_tables", on_delete: :cascade
  add_foreign_key "league_tables", "event_participants", column: "cancel_requested_by_id", on_delete: :nullify
  add_foreign_key "league_tables", "event_participants", column: "correction_requested_by_id", on_delete: :nullify
  add_foreign_key "league_tables", "event_participants", column: "opener_id", on_delete: :cascade
  add_foreign_key "league_tables", "events", on_delete: :cascade
  add_foreign_key "league_tables", "pods", on_delete: :nullify
  add_foreign_key "league_tables", "users", column: "cancel_decided_by_id", on_delete: :nullify
  add_foreign_key "league_tables", "users", column: "correction_decided_by_id", on_delete: :nullify
  add_foreign_key "no_internet_holds", "events", on_delete: :cascade
  add_foreign_key "no_internet_holds", "users", column: "released_by_id", on_delete: :nullify
  add_foreign_key "no_internet_holds", "users", on_delete: :nullify
  add_foreign_key "no_internet_updates", "events", on_delete: :cascade
  add_foreign_key "no_internet_updates", "users", on_delete: :nullify
  add_foreign_key "notifications", "users"
  add_foreign_key "players", "users"
  add_foreign_key "pods", "event_participants", column: "reported_by_participant_id", on_delete: :nullify
  add_foreign_key "pods", "rounds"
  add_foreign_key "post_likes", "posts"
  add_foreign_key "post_likes", "users"
  add_foreign_key "post_reports", "posts"
  add_foreign_key "post_reports", "users"
  add_foreign_key "posts", "events"
  add_foreign_key "posts", "users"
  add_foreign_key "push_subscriptions", "users", on_delete: :cascade
  add_foreign_key "ranking_contributions", "event_organizers", on_delete: :nullify
  add_foreign_key "ranking_contributions", "events", on_delete: :cascade
  add_foreign_key "ranking_contributions", "players", on_delete: :cascade
  add_foreign_key "results", "event_participants"
  add_foreign_key "results", "results", column: "superseded_by_id", on_delete: :nullify, deferrable: :deferred
  add_foreign_key "results", "rounds"
  add_foreign_key "results", "users", column: "recorded_by_user_id", on_delete: :nullify
  add_foreign_key "road_tickets", "event_participants", on_delete: :cascade
  add_foreign_key "road_tickets", "events", on_delete: :cascade
  add_foreign_key "road_tickets", "users", column: "given_by_id", on_delete: :nullify
  add_foreign_key "rooms", "events"
  add_foreign_key "rounds", "events"
  add_foreign_key "saved_circuits", "circuits"
  add_foreign_key "saved_circuits", "users"
  add_foreign_key "saved_events", "events"
  add_foreign_key "saved_events", "users"
  add_foreign_key "seatings", "event_participants"
  add_foreign_key "seatings", "pods"
  add_foreign_key "sessions", "users"
  add_foreign_key "standings_snapshots", "event_participants", on_delete: :cascade
  add_foreign_key "standings_snapshots", "events", on_delete: :cascade
  add_foreign_key "stream_kit_brands", "events", on_delete: :cascade
  add_foreign_key "stream_kit_brands", "stream_kit_kits", column: "kit_id", on_delete: :cascade
  add_foreign_key "stream_kit_docks", "stream_kit_kits", column: "kit_id", on_delete: :nullify
  add_foreign_key "stream_kit_docks", "users", on_delete: :cascade
  add_foreign_key "stream_kit_kits", "event_organizers", on_delete: :cascade
  add_foreign_key "stream_kit_kits", "events", on_delete: :nullify
  add_foreign_key "stream_kit_kits", "users", column: "granted_by_id", on_delete: :nullify
  add_foreign_key "stream_kit_pairings", "users", on_delete: :cascade
  add_foreign_key "stream_kit_reports", "events", on_delete: :nullify
  add_foreign_key "stream_kit_reports", "stream_kit_kits", column: "kit_id", on_delete: :cascade
  add_foreign_key "stream_kit_reports", "users", column: "solved_by_id", on_delete: :nullify
  add_foreign_key "stream_kit_reports", "users", on_delete: :nullify
  add_foreign_key "stream_kit_sponsors", "stream_kit_kits", column: "kit_id", on_delete: :cascade
  add_foreign_key "team_memberships", "teams"
  add_foreign_key "team_memberships", "users"
  add_foreign_key "teams", "users", column: "owner_id"
  add_foreign_key "users", "event_organizers", column: "organizes_as_id", on_delete: :nullify
  add_foreign_key "waitlist_signups", "users", column: "approved_by_id", on_delete: :nullify
end

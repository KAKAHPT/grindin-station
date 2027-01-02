# frozen_string_literal: true

# One audited action (written by Audit.record, never by model callbacks).
class AuditEvent < ApplicationRecord
  ACTIONS = %w[
    sign_in sign_in_failed sign_out sign_up oauth_sign_in oauth_failed
    password_reset_requested password_reset password_changed email_changed account_deleted
    email_confirmed confirmation_resent
    identity_linked identity_unlinked cedhpt_linked cedhpt_unlinked
    staff_added staff_removed
    result_corrected round_undone round_closed participant_dropped participant_readmitted event_state_changed
    late_player_seated
    event_corrected
    league_player_suspended league_player_unsuspended
    event_collab_invited event_collab_accepted event_collab_declined event_collab_removed event_collab_left
    league_table_cancel_decided league_end_changed
    infraction_added infraction_removed featured_changed featured_requested tier_changed
    metagame_excluded metagame_included
    event_off_site event_on_site organizer_off_site organizer_on_site
    road_tickets_saved road_tickets_auto_given road_event_excluded road_event_included
    judge_requested judge_approved judge_declined judge_revoked head_judge_marked
    judge_application_sent judge_application_withdrawn judge_application_accepted judge_application_declined
    rate_limited moxfield_blocked
    admin_granted admin_revoked organizes_as_set
    error_resolved data_exported
    organizer_approved organizer_declined organizer_revoked organizer_suspended organizer_restored
    account_blocked account_unblocked account_deleted_by_admin
    post_removed post_kept feed_paused feed_posting_switched module_switched format_counts_changed circuit_rules_changed
    euro_permission_changed euro_role_given euro_role_removed euro_page_changed
    euro_pool_set euro_share_set euro_event_submitted euro_event_added euro_event_sent_on euro_event_accepted
    euro_event_sent_back euro_event_declined euro_event_withdrawn euro_event_resubmitted euro_event_lowered
    euro_tickets_asked euro_tickets_granted euro_tickets_forwarded euro_tickets_declined euro_tickets_withdrawn
    euro_tickets_closed euro_ticket_given euro_ticket_approved euro_ticket_sent_back euro_ticket_paid
    euro_ticket_unpaid euro_change_asked euro_change_sent_on euro_change_sent_back euro_change_accepted
    euro_change_declined euro_change_withdrawn euro_article_published euro_article_unpublished euro_article_deleted
    euro_article_submitted euro_article_sent_back
    circuit_request_sent circuit_request_approved circuit_request_declined circuit_event_removed
    circuit_final_set circuit_final_invited circuit_final_removed circuit_final_put_back invitation_declined
    event_message_sent staff_message_sent judge_note_added deck_check_recorded judge_mark_added judge_mark_ended
    judge_call_asked_head judge_call_taken_back
    league_discord_connected league_discord_changed league_discord_disconnected discord_staff_command
    emergency_hold_taken emergency_hold_taken_back updated_from_emergency emergency_site_kept
    announcement_sent announcement_taken_down
    stream_kit_given stream_kit_changed stream_kit_new_link stream_kit_asked stream_kit_declined
    api_key_created api_key_changed api_key_taken api_asked api_given api_declined api_asking_switched
    community_invited community_message_sent
    team_page_changed
  ].freeze

  belongs_to :actor_user, class_name: "User", optional: true
  belongs_to :subject, polymorphic: true, optional: true
  belongs_to :event, optional: true

  validates :action, inclusion: { in: ACTIONS }

  scope :recent, -> { order(created_at: :desc) }
  scope :for_action, ->(action) { where(action: action) }
  scope :between, ->(from, to) { where(created_at: from..to) }
end

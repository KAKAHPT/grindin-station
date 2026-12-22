# frozen_string_literal: true

# Why a judge was called, in the reader's language (Judge Center).
module JudgeCallsHelper
  # What a person typed (never the ready-made "Judge requested"), then what the site says about the table.
  def judge_call_lines(call)
    [(call.reason unless ready_made_reason?(call.reason)), *call.details.map { |detail| judge_call_detail(detail) }]
      .compact_blank
  end

  private

  def ready_made_reason?(reason)
    I18n.available_locales.any? { |locale| reason == t("play.judge_requested", locale: locale) }
  end

  def judge_call_detail(detail)
    case detail["kind"]
    when "contested" then t("organizer.judge_calls.contested", text: detail["text"])
    when "opened_by" then t("organizer.judge_calls.opened_by", name: detail["name"])
    when "conflict"
      t("organizer.judge_calls.conflict", claims: detail["claims"].map { |claim| judge_call_claim(claim) }.join("; "))
    end
  end

  # "seat 1 says Win by Ana 2-1", "seat 3 says Draw".
  def judge_call_claim(claim)
    said = t("organizer.judge_calls.claim_#{claim['type'].downcase}", seat: claim["seat"] || "?", name: claim["name"])
    [said, claim["score"]].compact.join(" ")
  end
end

# frozen_string_literal: true

# Why a judge was called, in the reader's language (Judge Center).
module JudgeCallsHelper
  # What a person typed (never the ready-made "Judge requested"), then what the site says about the table.
  def judge_call_lines(call)
    [(call.reason unless ready_made_reason?(call.reason)), *call.details.map { |detail| judge_call_detail(detail) }]
      .compact_blank
  end

  # A person of a call, whose account may be gone.
  def judge_name(user) = user&.display_name || t("organizer.judge_tools.removed_user")

  # Who is on the call; the head judge it was passed to with their title.
  def judge_on_call(call, desk)
    name = judge_name(call.acknowledged_by)
    return name unless call.asked? && call.acknowledged_by_user_id == desk.head&.id

    t("organizer.judge_calls.ask.#{desk.head_kind}.on_call", name: name)
  end

  # "Appeal", or whom it was passed to.
  def judge_asked_what(call)
    return t("organizer.judge_calls.ask.appeal") if call.appeal

    t("organizer.judge_calls.ask.#{call.asked_of || 'head_judge'}.asked")
  end

  # The whole of a call passed on, once it is over: what was ruled, and what became of it when somebody decided.
  def judge_asked_words(call)
    ruled = t("organizer.judge_calls.ask.log", what: judge_asked_what(call), name: judge_name(call.asked_by),
                                               ruling: call.ruling.delete_suffix("."))
    return ruled unless call.ruling_outcome

    decided = t("organizer.judge_calls.ask.log_#{call.ruling_outcome}", name: judge_name(call.acknowledged_by))
    "#{ruled} #{decided}"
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

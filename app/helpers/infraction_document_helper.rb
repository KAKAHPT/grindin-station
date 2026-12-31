# frozen_string_literal: true

# The cells of the infraction document (organizer/infraction_documents/show). doc: JudgeCalls::Document.
module InfractionDocumentHelper
  # Hours, lengths and penalties stay on one line.
  UNBROKEN = %i[time called penalty waited took measured extra started ended length].freeze

  def doc_t(key, **) = t("organizer.infraction_document.#{key}", **)

  def doc_cell_class(column, wide)
    return "doc-text" if wide.include?(column)

    "doc-unbroken" if UNBROKEN.include?(column)
  end

  def doc_time(doc, time) = (l(time, format: doc.one_day? ? "%H:%M" : "%-d %b, %H:%M") if time)

  # Its round and its table: a cut by its name, a league's game by its own ("Game 12", with no table). A note or a deck
  # check whose table is gone kept the numbers.
  def doc_place(doc, record)
    pod = record.pod
    round = doc.round_of(pod)
    return doc_kept_place(doc, record) unless round

    [doc_round(round), (pod.number unless round.is_a?(LeagueGameRound))]
  end

  def doc_kept_place(doc, record)
    round = record.try(:round_number)
    return [round, record.try(:table_number)] unless doc.event.is_a?(League)

    [(t("leagues.game", n: round) if round), nil]
  end

  def doc_round(round) = round.is_a?(SwissRound) ? round.number : round.display_name

  # "4 min"; under a minute counts as one.
  def doc_minutes(seconds) = (doc_t("minutes", count: (seconds / 60).ceil) if seconds)

  def doc_length(from, to)
    return unless from && to

    hours, minutes = ((to - from) / 60).round.divmod(60)
    hours.positive? ? doc_t("hours", hours: hours, minutes: minutes) : doc_t("minutes", count: minutes)
  end

  def doc_extra(doc, round)
    doc.extra_tables(round).map do |pod|
      name = doc_t("columns.table") unless round.is_a?(LeagueGameRound)
      [name, (pod.number if name), "(+#{doc_t('minutes', count: pod.extra_time)})"].compact.join(" ")
    end.join(", ")
  end

  def doc_infraction(infraction)
    "#{infraction_word(:kinds, infraction.kind)}: #{infraction_word(:categories, infraction.category)}"
  end

  def doc_caller(doc, call) = call.participant&.real_name || doc.opened_by(call)

  # Without the line that says who opened it: they have their own column. Then what was ruled, on a call passed on.
  def doc_reason(doc, call)
    opener = doc.opened_by(call)
    lines = judge_call_lines(call) - [(t("organizer.judge_calls.opened_by", name: opener) if opener)]
    safe_join([*lines, (judge_asked_words(call) if call.asked?)].compact, tag.br)
  end

  def doc_call_judge(call)
    call.acknowledged_by&.display_name || (t("organizer.judge_calls.nobody") if call.unanswered?)
  end

  # Who or what a note is about.
  def doc_subject(doc, note)
    return note.event_participant.real_name if note.event_participant

    doc.event.is_a?(League) ? doc_place(doc, note).first : judge_note_subject(note)
  end

  # [key, figure, words]: extra time, deck checks and the wait only when there were any.
  def doc_figures(doc)
    counts = { infractions: doc.infractions.size, calls: doc.calls.size }
    more = { extra: doc.extra_count, checks: doc.checks.size }.reject { |_, count| count.zero? }
    wait = doc.average_wait
    [*doc_counts(counts), ([:wait, doc_minutes(wait), doc_t("figures.wait")] if wait), *doc_counts(more)].compact
  end

  def doc_counts(counts) = counts.map { |key, count| [key, count, doc_t("figures.#{key}", count: count)] }

  def doc_judges(doc)
    head = doc.head_judge
    others = doc.other_judges
    [(doc_t("head_judge", name: head.display_name) if head),
     (doc_t("judges", count: others.size, names: others.map(&:display_name).join(", ")) if others.any?)]
      .compact.join(" · ")
  end

  # The lengths announced: "5 rounds · Top 16".
  def doc_structure(event)
    return unless event.is_a?(Tournament)

    [(t("organizer.shell.swiss_rounds", count: event.swiss_rounds_count) if event.swiss_rounds_count.to_i.positive?),
     (t("organizer.top_cut_option", size: event.top_cut_size) if event.top_cut_size.to_i.positive?)].compact.join(" · ")
  end
end

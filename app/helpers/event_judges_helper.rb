# frozen_string_literal: true

# The judges in an event's Organizer box and the applications on its Staff page.
module EventJudgesHelper
  # What a verified judge is offered on the event's page: :sent (their application waits), :plays, :open, or nil when
  # there is nothing for them (everybody else, the event's own staff, whoever was declined).
  def judge_offer(event)
    return unless may_judge?(event)

    case event.judge_applications.find_by(user: current_user)&.state
    when "pending" then :sent unless event.over?
    when nil, "withdrawn", "accepted" then judge_opening(event)
    end
  end

  # "Looking for 2 more judges." and what the organizer offers.
  def judges_wanted_line(event, some:)
    missing = event.judges_missing
    key = some ? "judge_applications.looking_more" : "judge_applications.looking"
    line = missing ? t(key, count: missing) : t("judge_applications.looking_any")
    [line, event.judges_offer].compact.join(" ")
  end

  # Where a judge's name leads: their judge profile when they show it, else their profile; nil unless it is public.
  def judge_page(user)
    return unless user.handle.present? && user.visibility == "public"

    profile_path(user.handle, view: ("judge" if user.judge? && user.judge_public?), locale: params[:locale])
  end

  # "Community judge, Portugal. 7 events, 2 as head judge." Without the events for somebody who judged none yet.
  def judge_applicant_line(user, counts)
    who = [judge_type_line(user), (country_name(user.judge_country) if user.judge_country.present?)].compact.join(", ")
    events, head = counts
    return "#{who}." if events.zero?

    done = t("judge_applications.events", count: events)
    done = t("judge_applications.events_head", events: done, count: head) if head.positive?
    "#{who}. #{done}."
  end

  def judge_picture(user, size)
    if user.avatar.attached?
      return image_tag(url_for(user.avatar.variant(:thumb)), alt: "", width: size, height: size, class: "ej-pic",
                                                             loading: "lazy")
    end

    tag.span(user.display_name.first.upcase, class: "ej-pic ej-ini", "aria-hidden": "true")
  end

  private

  def may_judge?(event)
    current_user&.judge? && Features.on?(:judges) && event.persisted? && !current_user.staff_role_for(event)
  end

  def judge_opening(event)
    return unless event.takes_judges?

    EventStaff.plays?(event, current_user) ? :plays : :open
  end
end

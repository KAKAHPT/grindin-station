# frozen_string_literal: true

# Preview at /rails/mailers/judges_mailer/approved.
class JudgesMailerPreview < ActionMailer::Preview
  def approved
    JudgesMailer.approved(User.first)
  end
end

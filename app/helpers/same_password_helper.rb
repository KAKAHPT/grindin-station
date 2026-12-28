# frozen_string_literal: true

# A form with a new password written twice (same_password_controller): sign-up and the password reset.
module SamePasswordHelper
  def same_password_form = { controller: "same-password", action: "submit->same-password#send" }

  def same_password_field(which)
    { same_password_target: which, action: "input->same-password#typed blur->same-password#left" }
  end
end

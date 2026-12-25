# frozen_string_literal: true

# Every e-mail goes out through here: a mail server that is down, slow or asks to come back later is tried again for
# about an hour, instead of the mail being lost at the first refusal. A permanent refusal (an address that does not
# exist) is not tried again. A mail the server took just before the connection broke may arrive twice.
class MailDeliveryJob < ActionMailer::MailDeliveryJob
  TEMPORARY = [Net::OpenTimeout, Net::ReadTimeout, Net::SMTPServerBusy, Errno::ECONNREFUSED, Errno::ECONNRESET,
               Errno::EHOSTUNREACH, Errno::ENETUNREACH, Errno::EPIPE, Errno::ETIMEDOUT, EOFError, SocketError,
               OpenSSL::SSL::SSLError].freeze

  retry_on(*TEMPORARY, wait: :polynomially_longer, attempts: 8)
  # Two at a time: a mail server that does not answer leaves a job thread free for the live pages.
  limits_concurrency to: 2, key: ->(*) { "mail" }, duration: 2.minutes

  # net-smtp raises one error for every refused sign-in: a 4xx one ("454 temporary failure") is for later, a 5xx one
  # (wrong password) is final.
  def perform(...)
    super
  rescue Net::SMTPAuthenticationError => e
    raise unless e.message.start_with?("4")

    raise Net::SMTPServerBusy, e.message
  end
end

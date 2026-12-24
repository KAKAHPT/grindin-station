# frozen_string_literal: true

require "socket"

# The internet between the browser and the site, for tests of emergency mode: the browser goes to this little relay and
# not to the test server. Cut, nobody answers any more, neither the page nor its service worker, as when the venue's
# line is down (Chrome's own "offline" switch reaches the page alone).
class CutLine
  HOST = "127.0.0.1"

  def initialize(host, port)
    @to = [host, port]
    @open = []
    @port = 0
    join
  end

  def url = "http://#{HOST}:#{@port}"

  # The same address again, on the same port: the browser keeps what it has by address.
  def join
    @listener = TCPServer.new(HOST, @port)
    @port = @listener.addr[1]
    @accepting = Thread.new { loop { relay(@listener.accept) } }
    @accepting.report_on_exception = false
  end

  def cut
    @accepting.kill
    @listener.close
    @open.each { |socket| quietly { socket.close } }
    @open.clear
  end

  private

  def relay(browser)
    site = TCPSocket.new(*@to)
    @open.push(browser, site)
    [[browser, site], [site, browser]].each { |from, to| Thread.new { carry(from, to) } }
  end

  def carry(from, to)
    quietly { IO.copy_stream(from, to) }
    [from, to].each { |socket| quietly { socket.close } }
  end

  def quietly
    yield
  rescue IOError, SystemCallError
    nil
  end
end

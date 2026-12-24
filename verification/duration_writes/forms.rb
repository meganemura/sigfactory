# frozen_string_literal: true

# Writes one shop case a form into s/: a Duration is written to a number of a
# library's object, and the number is read back in a way that shows no plain
# call of its reader. One shop a form, since a call of the reader anywhere in
# the app closes the write for all.
#   ruby forms.rb && bin/probe --checker scarp s
# name => [body of Odd#odd, other code of the file]
SET = "http = Net::HTTP.new(\"a\")\n    http.open_timeout = 1.hour\n    "
SUB = ->(body) { "class Line < Net::HTTP\n#{body}\nend\n" }
LINE = "line = Line.new(\"a\")\n    line.open_timeout = 1.hour\n    "
FORMS = {
  "or_write" => ["#{SET}http.open_timeout ||= 1"],
  "and_write" => ["#{SET}x = (http.open_timeout &&= 2)\n    x"],
  "add_write" => ["#{SET}http.open_timeout += 1"],
  "or_write_first" => ["http = Net::HTTP.new(\"a\")\n    http.open_timeout = 1.hour if http\n    x = (http.open_timeout ||= 5)\n    x"],
  "symbol_block" => ["#{SET}[http].map(&:open_timeout).first"],
  "then_symbol" => ["#{SET}http.then(&:open_timeout)"],
  "method_object" => ["#{SET}http.method(:open_timeout).call"],
  "sent_name" => ["#{SET}http.public_send(:open_timeout)"],
  "alias_reader" => ["#{LINE}line.limit", SUB.("  alias limit open_timeout")],
  "alias_method_reader" => ["#{LINE}line.limit", SUB.("  alias_method :limit, :open_timeout")],
  "super_reader" => ["#{LINE}line.wait", SUB.("  def wait = open_timeout_of\n\n  private\n\n  def open_timeout_of = @open_timeout")],
  "ivar_in_subclass" => ["#{LINE}line.wait", SUB.("  def wait\n    @open_timeout\n  end")],
  "zsuper" => ["#{LINE}line.wait", "module Waits\n  def open_timeout\n    super\n  end\nend\n\n#{SUB.("  include Waits\n  alias wait open_timeout")}"],
  "delegated" => ["@http = Net::HTTP.new(\"a\")\n    @http.open_timeout = 1.hour\n    limit_open_timeout", nil, "delegate :open_timeout, to: :@http, prefix: :limit"],
  "multiple_write" => ["http = Net::HTTP.new(\"a\")\n    http.open_timeout, rest = 1.hour, 2\n    http.open_timeout.then { rest && _1 }"],
  "value_of_write" => ["http = Net::HTTP.new(\"a\")\n    x = (http.open_timeout = 1.hour)\n    x"],
  "value_of_write_in_list" => ["http = Net::HTTP.new(\"a\")\n    [(http.open_timeout = 1.hour)].first"],
  "write_last" => ["http = Net::HTTP.new(\"a\")\n    http.open_timeout = 1.hour"],
  "safe_write_last" => ["http = [Net::HTTP.new(\"a\"), nil].first\n    http&.open_timeout = 1.hour"],
  "writer_def_with_other_result" => ["wait_for(Net::HTTP.new(\"a\"))", nil, "def wait_for(http)\n    http.open_timeout = 1.hour\n    http.open_timeout ||= 3\n  end"],
  "uri_select" => ["uri = URI(\"http://a.b\")\n    uri.port = 80.seconds\n    uri.select(:port)"],
  "uri_first" => ["uri = URI(\"http://a.b\")\n    uri.port = 80.seconds\n    uri.select(:port).first"],
  "read_in_another_def" => ["@http = Net::HTTP.new(\"a\")\n    set\n    wait", nil, "def set\n    @http.open_timeout = 1.hour\n    nil\n  end\n\n  def wait = @http.open_timeout"],
  "read_by_symbol_in_another_def" => ["@http = Net::HTTP.new(\"a\")\n    set\n    wait", nil, "def set\n    @http.open_timeout = 1.hour\n    nil\n  end\n\n  def wait = @http.then(&:open_timeout)"],
  "write_by_or" => ["@http = Net::HTTP.new(\"a\")\n    set\n    wait", nil, "def set\n    @http.ssl_timeout ||= 1.hour\n    nil\n  end\n\n  def wait = @http.ssl_timeout"],
  "write_by_add" => ["@http = Net::HTTP.new(\"a\")\n    set\n    wait", nil, "def set\n    @http.open_timeout += 1.hour\n    nil\n  end\n\n  def wait = @http.open_timeout"],
  "write_by_or_here" => ["http = Net::HTTP.new(\"a\")\n    http.ssl_timeout ||= 1.hour\n    http.ssl_timeout"],
  "write_by_add_here" => ["http = Net::HTTP.new(\"a\")\n    http.open_timeout += 1.hour\n    http.open_timeout"],
  "multiple_write_of_local" => ["http = Net::HTTP.new(\"a\")\n    wait = 1.hour\n    http.open_timeout, rest = wait, 2\n    http.open_timeout.then { rest && _1 }"],
  "multiple_write_nested" => ["http = Net::HTTP.new(\"a\")\n    (http.open_timeout, rest), more = [1.hour, 2], 3\n    rest && more && http.open_timeout"],
  "multiple_write_lines" => ["http = Net::HTTP.new(\"a\")\n    http.open_timeout, rest =\n      1.hour, 2\n    rest && http.open_timeout"],
  "for_target" => ["http = Net::HTTP.new(\"a\")\n    for http.open_timeout in [1.hour]\n    end\n    http.open_timeout"],
  "sent_write" => ["@http = Net::HTTP.new(\"a\")\n    set\n    wait", nil, "def set\n    @http.public_send(:open_timeout=, 1.hour)\n    nil\n  end\n\n  def wait = @http.open_timeout"],
  "start_option" => ["@http = Net::HTTP.start(\"127.0.0.1\", PORT, open_timeout: 1.hour) { |one| one }\n    wait", "require \"socket\"\nSERVER = TCPServer.new(\"127.0.0.1\", 0)\nPORT = SERVER.addr[1]", "def wait = @http.open_timeout"],
  "start_option_local" => ["open.open_timeout", "require \"socket\"\nSERVER = TCPServer.new(\"127.0.0.1\", 0)\nPORT = SERVER.addr[1]", "def open\n    Net::HTTP.start(\"127.0.0.1\", PORT, open_timeout: 1.hour) { |one| one }\n    @http = Net::HTTP.start(\"127.0.0.1\", PORT, open_timeout: 1.hour)\n    @http\n  end"],
  "write_of_a_def" => ["@http = Net::HTTP.new(\"a\")\n    set\n    wait", nil, "def length = 1.hour\n\n  def set\n    @http.open_timeout = length\n    nil\n  end\n\n  def wait = @http.open_timeout"],
  "write_in_tap" => ["@http = Net::HTTP.new(\"a\").tap { |h| h.open_timeout = 1.hour }\n    wait", nil, "def wait = @http.open_timeout"],
  "forwarded_reader" => ["@http = Net::HTTP.new(\"a\")\n    @http.open_timeout = 1.hour\n    limit", nil, "extend Forwardable\n  def_delegator :@http, :open_timeout, :limit"],
  "untyped_receiver" => ["x = JSON.parse(\"[1]\").first\n    [x.clamp(1.second, 2.seconds), 5].last"],
  "untyped_receiver_block" => ["list = JSON.parse(\"[5]\")\n    list.each_slice(1.second) { |a| return a }\n    3"],
  "union_receiver" => ["x = [5, JSON.parse(\"[7]\").first].first\n    x.clamp(1.second, 3.seconds)"],
  "and_receiver" => ["x = JSON.parse(\"[7]\").first\n    x.is_a?(Integer) ? x * 5.minutes : 1"],
  "nil_receiver" => ["x = JSON.parse(\"[7]\").first\n    return 1 if x.nil?\n\n    y = x * 5.minutes\n    y.is_a?(Integer) ? y : 1"],
  "other_reader_in_template" => ["#{SET}http"],
  "timeout_argument" => ["Timeout.timeout(5.seconds) { |sec| sec }"],
  "timeout_argument_it" => ["Timeout.timeout(5.seconds) { it }"],
  "timeout_symbol" => ["Timeout.timeout(5.seconds, &:itself)"],
  "timeout_argument_sum" => ["Timeout.timeout(5.seconds) { |sec| sec * 2 }"],
  "timeout_default" => ["Timeout.timeout(5.seconds) { |*list| list.first }"],
  "timeout_kept" => ["kept = nil\n    Timeout.timeout(5.seconds) { |sec| kept = sec }\n    kept"],
  "timeout_included" => ["timeout(5.seconds) { |sec| sec }", nil, "include Timeout"]
}.freeze
ONLY = ENV["NAMES"]&.split(",")

FORMS.each do |name, (body, other, inside)|
  next if ONLY && !ONLY.include?(name)

  file = "require \"net/http\"\nrequire \"timeout\"\n\n#{other}\nclass Odd\n  #{inside}\n\n  def odd\n    #{body}\n  end\n\n  def plain\n    http = Net::HTTP.new(\"a\")\n    http.read_timeout = 5\n    \"x\"\n  end\nend\n"
  File.write("s/#{name}_shop_cases.rb", <<~CASE)
    SHOP = { "write" => { "app/models/odd.rb" => #{file.dump} } }.freeze
    CASES = [["#{name}", "Odd.new.odd", ":odd", "Odd#odd"], ["#{name} control", "Odd.new.plain", '"x"', "Odd#plain"]].freeze
  CASE
end

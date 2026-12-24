# frozen_string_literal: true

require "net/http"

# A method of the app's own under a name that a number of a library's has,
# where code gives the library's one a length of time. A read of the app's
# own shows what the app gives it: a length where some write gives one, by
# any way, and the app's own value where none does. Each form writes a name
# of its own, as in shop_cases.rb.
LENGTH = "Instance[%w[ActiveSupport::Duration Object ActiveSupport::Tryable Kernel BasicObject]]"
THEIRS = ->(name) { "    http = Net::HTTP.new(\"a\")\n    http.#{name}, rest = 1.hour, 2\n    http.start if rest.nil?\n" }
FORMS = {
  "an attribute given a length where it is empty" => ["open_timeout", "    line = Line.new\n    line.open_timeout ||= 1.hour\n    line.open_timeout", "  class Line\n    attr_accessor :open_timeout\n  end\n", LENGTH],
  "an attribute that a length is added to" => ["read_timeout", "    line = Line.new\n    line.read_timeout = 5\n    line.read_timeout += 1.hour\n    line.read_timeout", "  class Line\n    attr_accessor :read_timeout\n  end\n", LENGTH],
  "an attribute of a multiple write" => ["write_timeout", "    line = Line.new\n    line.write_timeout = 5\n    line.write_timeout, rest = 1.hour, 2\n    rest && line.write_timeout", "  class Line\n    attr_accessor :write_timeout\n  end\n", LENGTH],
  "an attribute of a loop" => ["ssl_timeout", "    line = Line.new\n    line.ssl_timeout = 5\n    for line.ssl_timeout in [1.hour] do line.to_s end\n    line.ssl_timeout", "  class Line\n    attr_accessor :ssl_timeout\n  end\n", LENGTH],
  "an attribute written by its name" => ["keep_alive_timeout", "    line = Line.new\n    line.keep_alive_timeout = 5\n    line.public_send(:keep_alive_timeout=, 1.hour)\n    line.keep_alive_timeout", "  class Line\n    attr_accessor :keep_alive_timeout\n  end\n", LENGTH],
  "a delegate" => ["continue_timeout", "    line = Line.new\n    line.http.continue_timeout = 1.hour\n    line.continue_timeout", "  class Line\n    delegate :continue_timeout, to: :http\n\n    def http = @http ||= Net::HTTP.new(\"a\")\n  end\n", LENGTH],
  "a def that hands it on" => ["max_retries", "    line = Line.new\n    line.http.send(:instance_variable_set, :@max_retries, 1.hour)\n    line.max_retries", "  class Line\n    def http = @http ||= Net::HTTP.new(\"a\")\n\n    def max_retries = http.max_retries\n  end\n", LENGTH],
  "a member of a Struct" => ["min_version", "    line = Line.new(5)\n    line.min_version ||= 1.hour\n    line.min_version += 1.hour\n    line.min_version", "  Line = Struct.new(:min_version)\n", LENGTH],
  "an attribute that no length is given (right)" => ["verify_depth", "    line = Line.new\n    line.verify_depth ||= \"deep\"\n    line.verify_depth", "  class Line\n    attr_accessor :verify_depth\n  end\n", "\"deep\""],
  "a def of the app's (right)" => ["local_port", "    Line.new.local_port", "  class Line\n    def local_port = \"left\"\n  end\n", "\"left\""]
}.freeze
SHOP = {
  "write" => FORMS.values.each_with_index.to_h { |(name, body, more, _), at| ["app/models/own_wait#{at}.rb", "require \"net/http\"\n\nclass OwnWait#{at}\n#{more}\n  def give\n#{THEIRS.call(name)}  end\n\n  def ask\n#{body}\n  end\nend\n"] }
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, _, _, value)), at| [name, nil, value, "OwnWait#{at}#ask"] }.freeze

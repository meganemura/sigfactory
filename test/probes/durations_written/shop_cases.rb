# frozen_string_literal: true

require "net/http"

# A number of a library's object that code gives a length of time, read by
# another way than a call on the variable that was written. Each form writes
# a number of its own, since a write holds the readers of that name in the
# whole app.
LENGTH = "Instance[%w[ActiveSupport::Duration Object ActiveSupport::Tryable Kernel BasicObject]]"
FORMS = {
  "read by a symbol" => ["    http = Net::HTTP.new(\"a\")\n    http.open_timeout = 1.hour\n    [http].map(&:open_timeout).first", "", LENGTH],
  "read in another def" => ["    set\n    wait", "  def set\n    @http = Net::HTTP.new(\"a\")\n    @http.read_timeout = 1.hour\n    nil\n  end\n\n  def wait = @http.read_timeout\n", LENGTH],
  "read under a second name" => ["    line = Line.new(\"a\")\n    line.write_timeout = 1.hour\n    line.limit", "  class Line < Net::HTTP\n    alias limit write_timeout\n  end\n", LENGTH],
  "written with others" => ["    http = Net::HTTP.new(\"a\")\n    http.keep_alive_timeout, rest = 1.hour, 2\n    http.keep_alive_timeout.then { rest && _1 }", "", LENGTH],
  "read by super" => ["    line = Slow.new(\"a\")\n    line.ssl_timeout = 1.hour\n    line.wait", "  class Slow < Net::HTTP\n    def ssl_timeout\n      super\n    end\n\n    def wait = ssl_timeout\n  end\n", LENGTH],
  "read by the name of a component" => ["    uri = URI(\"http://a.b\")\n    uri.port = 80.seconds\n    uri.select(:port).first", "", LENGTH],
  "the value of the write (right)" => ["    http = Net::HTTP.new(\"a\")\n    length = (http.continue_timeout = 1.hour)\n    length", "", LENGTH],
  "a number that no length is given (right)" => ["    http = Net::HTTP.new(\"a\")\n    http.max_retries = 3\n    http.max_retries", "", "3"]
}.freeze
SHOP = {
  "write" => FORMS.values.each_with_index.to_h { |(body, more, _), at| ["app/models/wait#{at}.rb", "require \"net/http\"\n\nclass Wait#{at}\n#{more}\n  def ask\n#{body}\n  end\nend\n"] }
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, _, value)), at| [name, nil, value, "Wait#{at}#ask"] }.freeze

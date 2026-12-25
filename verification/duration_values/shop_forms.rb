# frozen_string_literal: true

# A length of time that reaches a number of Net::HTTP by a write with no call of its writer. A form a shop has a name of the library of its own.
NAMES = %w[open_timeout read_timeout write_timeout keep_alive_timeout ssl_timeout continue_timeout].freeze
one = ->(group, forms) {
  files = {}
  defs = forms.each_with_index.map do |(name, (body, value, before)), at|
    up = "Z#{name.to_s.split("_").map(&:capitalize).join}"
    word = NAMES.fetch(at)
    # `odd` stands in for the reader's value, so each class answers ask alone.
    files["app/services/#{up.gsub(/(?<!^)([A-Z])/, '_\1').downcase}.rb"] = "require \"net/http\"\n\nclass #{up}\n  #{body.gsub("TIMEOUT", word)}\n\n  def ask\n    #{before&.gsub("TIMEOUT", word)}\n#{value ? "    http = Net::HTTP.new(\"a\")\n    http.#{word}, rest = #{value}, 2\n    http.#{word}\n" : "    #{word}_of\n"}  end\nend\n"
    "  def z#{name} = #{up}.new.ask\n"
  end
  files["app/services/qq.rb"] = "class Qq\n#{defs.join}end\n"
  [group, files, "Qq"]
}
own = ->(rest) { "def TIMEOUT_of = @http.TIMEOUT\n\n  #{rest}" }
[
  one["new here", {
    right: ["def rhigh = 5", "rhigh"],
    struct_length: ["Span = Struct.new(:length)\n  def span = Span.new(1.hour)", "span.length"],
    struct_until: ["Span = Data.define(:until)\n  def tspan = Span.new(until: 1.hour)", "tspan.until"],
    pushed: ["def plist = (pl = []; pl << 1.hour; pl)", "plist.first"],
    literal: ["", "1.hour"]
  }],
  one["handed", {
    right: ["def rhigh = 5", "rhigh"],
    keyword: [own["def put(kwait:) = (@http.TIMEOUT, @rest = kwait, 2)"], nil, "@http = Net::HTTP.new(\"a\")\n    put(kwait: 1.hour)"],
    made: ["class Inner\n    def initialize(iwait)\n      @http = Net::HTTP.new(\"a\")\n      @http.TIMEOUT, @rest = iwait, 2\n    end\n\n    def read = @http.TIMEOUT\n  end\n\n  def TIMEOUT_of = Inner.new(1.hour).read", nil, ""],
    twice: [own["def outer(owait) = put(owait)\n\n  def put(pwait) = (@http.TIMEOUT, @rest = pwait, 2)"], nil, "@http = Net::HTTP.new(\"a\")\n    outer(1.hour)"],
    sent: [own["def put(swait) = (@http.TIMEOUT, @rest = swait, 2)"], nil, "@http = Net::HTTP.new(\"a\")\n    send(:put, 1.hour)"],
    plain: [own["def put(lwait) = (@http.TIMEOUT, @rest = lwait, 2)"], nil, "@http = Net::HTTP.new(\"a\")\n    put(1.hour)"]
  }],
  one["both", {
    attr_reader: ["attr_reader :await\n  def initialize = @await = 1.hour", "await"],
    index_write: ["", "opts[:wait]", "opts = {}\n    opts[:wait] = 1.hour"],
    aliased: ["def pause = 1.hour\n  alias zwait pause", "zwait"],
    yielded: ["def ask_in\n    http = Net::HTTP.new(\"a\")\n    http.TIMEOUT, rest = yield, 2\n    http.TIMEOUT\n  end\n\n  def TIMEOUT_of = ask_in { 1.hour }", nil, ""],
    class_attribute: ["class_attribute :cwait, default: 1.hour", "cwait"],
    pattern: ["", "pwait", "{ pwait: 1.hour } => { pwait: }"]
  }]
]

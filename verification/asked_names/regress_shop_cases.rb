# frozen_string_literal: true

# Strings and macros that cannot reach the private methods or class methods of these classes.
K = ->(name) { "class #{name}\n  def one = keep_#{name.downcase}(1)\n  def self.size_#{name.downcase} = 1\n\n  private\n\n  def keep_#{name.downcase}(item)\n    @kept = item\n  end\nend\n" }
EXTRAS = {
  "none" => "class Extra; end\n",
  "each" => "class Extra\n  class_eval(\"def each(&block) = [1].each(&block)\")\nend\n",
  "map" => "class Extra\n  class_eval(\"def go = [1].map(&:to_s)\")\nend\n",
  "send_lit" => "class Extra\n  class_eval(\"def go = send(:size)\")\nend\n",
  "alias" => "class Extra\n  def a = 1\n  class_eval(\"alias_method :b, :a\")\nend\n",
  "define" => "class Extra\n  class_eval(\"define_method(:b) { 1 }\")\nend\n",
  "try" => "class Extra\n  class_eval(\"def go(x) = x.try(:size)\")\nend\n",
  "try_block" => "class Extra\n  class_eval(\"def go(x) = x.try { |y| y }\")\nend\n",
  "respond" => "class Extra\n  class_eval(\"def go(x) = x.respond_to?(:size) && x.method(:size).call\")\nend\n",
  "delegate" => "class Extra\n  class_eval(\"delegate :size, to: :name\")\nend\n",
  "warning" => "class Extra\n  class_eval(\"attr_reader :a\\nattr_writer :b\", __FILE__, __LINE__)\nend\n",
  "block_pass" => "class Extra\n  class_eval(\"def go(&b) = [1].map(&b)\")\nend\n",
  "macro" => "module Notes\n  def self.on(klass) = klass.define_method(:body) { 1 }\nend\n"
}
EXTRAS["request_method"] = "class Extra\n  class_eval(\"def verb(request) = request.method\")\nend\n"
extra = ENV["EXTRA"] || "request_method"
SHOP = { "write" => { "app/models/keeper.rb" => K.("Keeper"), "app/models/extra.rb" => EXTRAS.fetch(extra) } }.freeze
CASES = [["RG #{extra}", nil, "1", "Keeper#keep_keeper"], ["RG control: a class method", nil, "1", "Keeper.size_keeper"]].freeze

# A private class method is called on self alone, so its calls give the
# type of its parameter. Each class below is called in one way more, with
# a number, which the type must hold; the two controls are not.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/desk1.rb" => "class Desk1\n  class << self\n    def run = give1(\"a\")\n\n    private\n      def give1(text) = text.upcase + \"b\"\n  end\nend\n",
    "app/models/desk2.rb" => "class Desk2\n  def self.run = give2(\"a\")\n  def self.give2(text) = text.upcase + \"b\"\n  private_class_method :give2\nend\n",
    "app/models/low2.rb" => "class Low2 < Desk2\n  def self.go = give2(7)\nend\n",
    "app/models/desk3.rb" => "class Desk3\n  class << self\n    def run = give3(\"a\")\n\n    private\n      def give3(text) = text.upcase + \"b\"\n  end\nend\n",
    "app/models/go3.rb" => "class Go3\n  def go = Desk3.send(:give3, 7)\nend\n",
    "app/models/desk4.rb" => "class Desk4\n  class << self\n    def run = give4(\"a\")\n\n    private\n      def give4(text) = text.upcase + \"b\"\n  end\nend\n",
    "app/models/go4.rb" => "class Go4\n  def go = Desk4.method(:give4).call(7)\nend\n",
    "app/models/desk5.rb" => "class Desk5\n  class << self\n    def run = give5(\"a\")\n\n    private\n      def give5(text) = text.upcase + \"b\"\n  end\nend\n",
    "app/models/go5.rb" => "class Go5\n  def go = Desk5.instance_eval { give5(7) }\nend\n",
    "app/models/desk6.rb" => "class Desk6\n  class << self\n    def run = give6(\"a\")\n\n    private\n      def give6(text) = text.upcase + \"b\"\n  end\nend\n",
    "lib/late6.rb" => "module Late6\n  def self.go\n    Desk6.public_class_method(:give6)\n    Desk6.give6(7)\n  end\nend\n",
    "app/models/desk7.rb" => "class Desk7\n  class << self\n    def run = give7(\"a\")\n\n    private\n      def give7(text) = text.upcase + \"b\"\n  end\nend\n",
    "lib/late7.rb" => "module Late7\n  def self.go\n    Desk7.singleton_class.alias_method(:take7, :give7)\n    Desk7.send(:take7, 7)\n  end\nend\n",
    "app/models/desk8.rb" => "class Desk8\n  class << self\n    def run = give8(\"a\")\n\n    private\n      def give8(text) = text.upcase + \"b\"\n  end\nend\n",
    "lib/late8.rb" => "module Late8\n  def go = give8(7)\n  def self.mix = Desk8.extend(self)\nend\n",
    "app/models/desk9.rb" => "class Desk9\n  class << self\n    def run = give9(\"a\")\n\n    private\n      def give9(text) = text.upcase + \"b\"\n  end\nend\n",
    "lib/late9.rb" => "module Late9\n  def self.go = Class.new(Desk9) { def self.go = give9(7) }.go\nend\n",
    "app/models/desk10.rb" => "class Desk10\n  class << self\n    def run = give10(\"a\")\n\n    private\n      def give10(text) = text.upcase + \"b\"\n  end\nend\n",
    "lib/late10.rb" => "module Late10\n  def self.go\n    Desk10.define_singleton_method(:more) { give10(7) }\n    Desk10.more\n  end\nend\n",
    "app/models/desk11.rb" => "class Desk11\n  class << self\n    def run = give11(\"a\")\n\n    private\n      def give11(text) = text.upcase + \"b\"\n  end\nend\n",
    "lib/late11.rb" => "module Late11\n  def self.go\n    class << Desk11\n      def more = give11(7)\n    end\n    Desk11.more\n  end\nend\n",
    "app/models/desk12.rb" => "class Desk12\n  class << self\n    def run = give12(\"a\")\n\n    private\n      def give12(text) = text.upcase + \"b\"\n  end\nend\n",
    "app/models/go12.rb" => "class Go12\n  def go(args) = Desk12.send(:give12, *args)\nend\n",
    "app/models/desk13.rb" => "class Desk13\n  class << self\n    def run = give13(\"a\")\n\n    private\n      def give13(text) = text.upcase + \"b\"\n  end\nend\n",
    "app/models/go13.rb" => "class Go13\n  def go = Desk13.instance_eval(\"give13(7)\")\nend\n",
    "app/models/desk14.rb" => "class Desk14\n  class << self\n    def run = give14(\"a\")\n\n    private\n      def give14(text) = text.upcase + \"b\"\n  end\nend\n",
    "lib/tasks/go14.rake" => "task(:go14) { Desk14.send(:give14, 7) }\n",
    "app/models/desk20.rb" => "class Desk20\n  def self.run = give20(\"a\")\n  def self.give20(text) = text.upcase + \"b\"\n  private_class_method :give20\nend\n"
  }
}.freeze
CASES = [
  ["control", nil, "\"a\"", "Desk1#self.give1(text)"],
  ["a class below", nil, "7", "Desk2#self.give2(text)"],
  ["send by the name", nil, "7", "Desk3#self.give3(text)"],
  ["a method object", nil, "7", "Desk4#self.give4(text)"],
  ["a block of instance_eval", nil, "7", "Desk5#self.give5(text)"],
  ["made public", nil, "7", "Desk6#self.give6(text)"],
  ["an alias", nil, "7", "Desk7#self.give7(text)"],
  ["a module extended later", nil, "7", "Desk8#self.give8(text)"],
  ["a class made from it", nil, "7", "Desk9#self.give9(text)"],
  ["a singleton method", nil, "7", "Desk10#self.give10(text)"],
  ["a def in class << the class", nil, "7", "Desk11#self.give11(text)"],
  ["a hash splat", nil, "7", "Desk12#self.give12(text)"],
  ["an eval of text", nil, "7", "Desk13#self.give13(text)"],
  ["a Rake task", nil, "7", "Desk14#self.give14(text)"],
  ["control, private_class_method", nil, "\"a\"", "Desk20#self.give20(text)"]
].freeze

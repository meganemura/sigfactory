# frozen_string_literal: true

# A constant of a library that a mixin puts in front of the class of the check.
load File.expand_path("entry_replaced.rb", __dir__)
FORMS.clear
P = ->(line, own = "class Parser\nend\n") { own + REC.gsub("Card", "Parser") + line + "\n" }
PS = "class Parser\nend\nclass Desk\n  def take: (Parser item) -> untyped\nend\n"
RUN = "Desk.new.take(JSON::Parser.allocate); $seen == 7"
["module Mid\n  include JSON\nend\nDesk.include(Mid)", "k = Desk\nk.include(JSON)", "Desk.public_send(:include, JSON)", "Desk.class_eval { include JSON }", "Desk.class_eval(\"include JSON\")", "Desk.instance_method(:take); Desk.method(\"include\").call(JSON)", "class Object\n  include Process\nend\nclass Desk\n  include JSON\nend", "Other = Desk\nOther.include(JSON)", "class Desk\n  include(JSON) if JSON\nend", "class Desk\n  [JSON].each { include _1 }\nend"].each { |l| FORMS << ["mix: #{l.tr("\n", " ")}", P[l], PS, I, RUN] }
FORMS << ["mix: superclass", "class Parser\nend\nclass Base\nend\n" + REC.gsub("Card", "Parser").sub("Desk", "Desk < Base") + "Base.include(JSON)\n", PS.sub("class Desk", "class Base\nend\nclass Desk < Base"), I, RUN]
FORMS << ["mix: class << self, extend", "class Parser\nend\nclass Desk\n  class << self\n    def take(item)\n      raise unless Parser === item\n      $seen = Parser.equal?(::Parser) ? 0 : 7\n    end\n  end\nend\nDesk.extend(JSON)\n", "class Parser\nend\nclass Desk\n  def self.take: (Parser item) -> untyped\nend\n", CI, "Desk.take(JSON::Parser.allocate); $seen == 7"]
FORMS << ["ok: absolute", "class Parser\nend\nclass Desk\n  include JSON\n  def take(item)\n    raise unless ::Parser === item\n    $seen = item\n  end\nend\n", PS, I, "(Desk.new.take(JSON::Parser.allocate) rescue 0); $seen"]
FORMS << ["ok: another class mixes", P["class Tin\n  include JSON\nend"], PS, I, "(Desk.new.take(JSON::Parser.allocate) rescue 0); $seen"]

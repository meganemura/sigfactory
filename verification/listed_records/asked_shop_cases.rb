# frozen_string_literal: true

# `Coupon.create(attrs).tap(&:code)` keeps a record where no Array answers
# `code`, since a list raises there. Ways to give an Array that name, and ways
# for the list to leave before it is asked. Each may take the types of all, so
# run them one at a time: ONLY=ab. In the form of bin/probe, whose value is what
# the call beside each name gives in Rails.
ASK = "create(attrs).tap(&:code)"
INIT = ->(text) { { "config/initializers/zz.rb" => "#{text}\n" } }
WORDS = {
  "aa" => ["a def on Array", INIT.("class Array\n  def code = 1\nend"), ASK, "[]"],
  "ab" => ["attr_accessor on Array", INIT.("Array.attr_accessor(:code)"), ASK, "[]"],
  "ac" => ["delegate on Array", INIT.("Array.delegate(:code, to: :size)"), ASK, "[]"],
  "ad" => ["def_delegators on Array", INIT.("Array.extend(Forwardable)\nArray.def_delegators(:first, :code)"), ASK, "[]"],
  "ae" => ["alias on Array", INIT.("Array.alias_method(:code, :size)"), ASK, "[]"],
  "af" => ["a module included in Array", INIT.("module Zcode\n  def code = 1\nend\nArray.include(Zcode)"), ASK, "[]"],
  "ag" => ["a module with an attr included by each", INIT.("module Zcode\n  attr_reader :code\nend\n[Array].each { |kind| kind.include(Zcode) }"), ASK, "[]"],
  "ah" => ["a def on Object", INIT.("class Object\n  def code = 1\nend"), ASK, "[]"],
  "ai" => ["a def in Kernel", INIT.("module Kernel\n  def code = 1\nend"), ASK, "[]"],
  "aj" => ["a def in Enumerable", INIT.("module Enumerable\n  def code = 1\nend"), ASK, "[]"],
  "ak" => ["method_missing on Array", INIT.("class Array\n  def method_missing(name, *) = name == :code ? 1 : super\n  def respond_to_missing?(name, *) = name == :code || super\nend"), ASK, "[]"],
  "al" => ["class_eval of a text", INIT.("Array.class_eval(\"def code = 1\")"), ASK, "[]"],
  "am" => ["send of include", INIT.("module Zcode\n  def code = 1\nend\nArray.send(:include, Zcode)"), ASK, "[]"],
  "an" => ["a made module", INIT.("Array.include(Module.new { def code = 1 })"), ASK, "[]"],
  "ao" => ["a made module, a joined name", INIT.("Array.include(Module.new { define_method(%w[co de].join) { 1 } })"), ASK, "[]"],
  "ap" => ["a macro of a module extended, a text", INIT.("module Zmac\n  def zgive(name) = class_eval(\"def \#{name} = 1\")\nend\nArray.extend(Zmac)\nArray.zgive(:code)"), ASK, "[]"],
  "aq" => ["a macro of a module extended, define_method", INIT.("module Zmac\n  def zgive(name) = define_method(name) { 1 }\nend\nArray.extend(Zmac)\nArray.zgive(:code)"), ASK, "[]"],
  "ar" => ["a macro in Module, a text", INIT.("class Module\n  def zgive(name) = class_eval(\"def \#{name} = 1\")\nend\nArray.zgive(:code)"), ASK, "[]"],
  "as" => ["public_send of a value", INIT.("way = %w[define_method].first\nArray.public_send(way, :code) { 1 }"), ASK, "[]"],
  "at" => ["public_send of a value on a value", INIT.("way = %w[define_method].first\n[Array].each { |kind| kind.public_send(way, :code) { 1 } }"), ASK, "[]"],
  "au" => ["a prepend of a value", INIT.("module Zcode\n  def self.zname = %w[co de].join\n  define_method(zname) { 1 }\nend\nArray.prepend([Zcode].first)"), ASK, "[]"],
  "av" => ["the tap of Array", INIT.("class Array\n  def tap = self\nend"), ASK, "[]"],
  "aw" => ["the tap of Array by a joined name", INIT.("Array.define_method(%w[ta p].join) { |*| self }"), ASK, "[]"],
  "ax" => ["a struct's module", INIT.("Array.include(Struct.new(:code).instance_method(:code).then { |m| Module.new { define_method(:code) { 1 } } })"), ASK, "[]"],
  "az" => ["kept by an argument", {}, "create(attrs).tap { |made| made.code(@zkept = made) }\n  rescue ArgumentError, NoMethodError\n    @zkept", "[]"],
  "ba" => ["kept by an argument, a local", {}, "kept = nil\n    create(attrs).tap { |made| made.code(kept = made) }\n  rescue ArgumentError, NoMethodError\n    kept", "[]"],
  "bb" => ["an argument that breaks", {}, "create(attrs).tap { |made| made.code((break made if true)) }", "[]"],
  "bc" => ["an argument that returns", {}, "create(attrs).tap { |made| made.code((return made if true)) }", "[]"],
  "bd" => ["an argument that goes to the next", {}, "create(attrs).tap { |made| made.code((next if true)) }", "[]"],
  "be" => ["a block argument that breaks", {}, "create(attrs).tap { |made| made.code(&(break made if true)) }", "[]"],
  "bf" => ["a writer whose value breaks", {}, "create(attrs).tap { |made| made.code = (break made if true) }", "[]"],
  "bg" => ["an index whose value breaks", {}, "create(attrs).tap { |made| made.code[(break made if true)] }", "[]"],
  "bh" => ["a chain whose argument breaks", {}, "create(attrs).tap { |made| made.code((break made if true)).size }", "[]"],
  "bi" => ["a rescue in the block", {}, "create(attrs).tap do |made|\n      made.code\n    rescue NoMethodError\n      nil\n    end", "[]"],
  "bj" => ["a rescue beside the call", {}, "create(attrs).tap { |made| made.code rescue nil }", "[]"],
  "bk" => ["a safe call", {}, "create(attrs).tap { |made| made&.code.to_s if false }", "[]"],
  "bl" => ["a shadowed name", {}, "create(attrs).tap { |made; code| code }", "[]"],
  "bm" => ["numbered", {}, "create(attrs).tap { _1.code rescue 1 }", "[]"],
  "bn" => ["a nested block", {}, "create(attrs).tap { |made| [1].each { made.size } }", "[]"],
  "bo" => ["a list taken apart", {}, "create(attrs).tap { |made, | made }", "[]"],
  "bp" => ["a default", {}, "create(attrs).tap { |made = nil| made.size }", "[]"],
  "bq" => ["two on one line", {}, "[create({ code: \"a\" }).tap(&:code), create(attrs)].last", "[]"],
  "br" => ["two on one line, one over two", {}, "[create({ code: \"a\" }).tap(&:code), create(\n      attrs)].last", "[]"],
  "bs" => ["two, both asked, one rescued", {}, "[create({ code: \"a\" }).tap(&:code), (create(attrs).tap { |m| m.code((break m if true)) })].last", "[]"],
  "bt" => ["a name Array has by Rails", {}, "create(attrs).tap(&:to_param)", "[]"],
  "bu" => ["a name Array has by Rails, second", {}, "create(attrs).tap(&:third)", "[]"],
  "bv" => ["a name Object has", {}, "create(attrs).tap(&:presence)", "[]"],
  "bw" => ["a private name", {}, "create(attrs).tap(&:itself)", "[]"],
  "bx" => ["handed to a lambda", {}, "create(attrs).tap(&->(made) { made.size })", "[]"],
  "by" => ["asked in place, kept before", {}, "(made = create(attrs)).tap(&:code)\n  rescue NoMethodError\n    made", "[]"],
  "bz" => ["asked in place by a parenthesis", {}, "((@zmade = create(attrs))).code\n  rescue NoMethodError\n    @zmade", "[]"],
  "ca" => ["right, tap of a symbol", {}, "create(attrs).tap(&:code)", "right"],
  "cb" => ["right, tap of a block", {}, "create(attrs).tap { |made| made.code.to_s }", "right"],
  "da" => ["late, include", { "app/models/zlateda.rb" => "class Zlateda\n  def self.go(kind = Array)\n    Array.include(Zcode)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlateda.go\n    create(attrs).tap(&:code)", "[]"],
  "db" => ["late, include on a parameter", { "app/models/zlatedb.rb" => "class Zlatedb\n  def self.go(kind = Array)\n    kind.include(Zcode)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedb.go\n    create(attrs).tap(&:code)", "[]"],
  "dc" => ["late, include of a name's constant", { "app/models/zlatedc.rb" => "class Zlatedc\n  def self.go(kind = Array)\n    Array.include(Object.const_get(\"Zcode\"))\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedc.go\n    create(attrs).tap(&:code)", "[]"],
  "dd" => ["late, include of a list's first", { "app/models/zlatedd.rb" => "class Zlatedd\n  def self.go(kind = Array)\n    Array.include([Zcode].first)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedd.go\n    create(attrs).tap(&:code)", "[]"],
  "de" => ["late, include by send", { "app/models/zlatede.rb" => "class Zlatede\n  def self.go(kind = Array)\n    Array.send(:include, Zcode)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatede.go\n    create(attrs).tap(&:code)", "[]"],
  "df" => ["late, include by a method object", { "app/models/zlatedf.rb" => "class Zlatedf\n  def self.go(kind = Array)\n    Array.method(:include).call(Zcode)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedf.go\n    create(attrs).tap(&:code)", "[]"],
  "dg" => ["late, include by a symbol", { "app/models/zlatedg.rb" => "class Zlatedg\n  def self.go(kind = Array)\n    [Zcode].each(&Array.method(:include))\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedg.go\n    create(attrs).tap(&:code)", "[]"],
  "dh" => ["late, append_features", { "app/models/zlatedh.rb" => "class Zlatedh\n  def self.go(kind = Array)\n    Zcode.send(:append_features, Array)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedh.go\n    create(attrs).tap(&:code)", "[]"],
  "di" => ["late, into Enumerable", { "app/models/zlatedi.rb" => "class Zlatedi\n  def self.go(kind = Array)\n    Enumerable.include(Zcode)\n    Array.include(Enumerable.dup)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedi.go\n    create(attrs).tap(&:code)", "[]"],
  "dj" => ["late, into Object", { "app/models/zlatedj.rb" => "class Zlatedj\n  def self.go(kind = Array)\n    Object.include(Zcode)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedj.go\n    create(attrs).tap(&:code)", "[]"],
  "dk" => ["late, prepend", { "app/models/zlatedk.rb" => "class Zlatedk\n  def self.go(kind = Array)\n    Array.prepend(Zcode)\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\n" }, "Zlatedk.go\n    create(attrs).tap(&:code)", "[]"],
  "dl" => ["late, a module of a constant's hash", { "app/models/zlatedl.rb" => "class Zlatedl\n  def self.go(kind = Array)\n    Array.include(ZCODES.fetch(:a))\n  end\nend\n", "config/initializers/zz.rb" => "module Zcode\n  def code = 1\nend\nZCODES = { a: Zcode }.freeze\n" }, "Zlatedl.go\n    create(attrs).tap(&:code)", "[]"],
  "dm" => ["late, a def by class_eval", { "app/models/zlatedm.rb" => "class Zlatedm\n  def self.go(kind = Array)\n    Array.class_eval { def code = 1 }\n  end\nend\n" }, "Zlatedm.go\n    create(attrs).tap(&:code)", "[]"],
  "dn" => ["late, a def by define_method", { "app/models/zlatedn.rb" => "class Zlatedn\n  def self.go(kind = Array)\n    Array.define_method(:code) { 1 }\n  end\nend\n" }, "Zlatedn.go\n    create(attrs).tap(&:code)", "[]"],
  "do" => ["late, a def by define_method on a parameter", { "app/models/zlatedo.rb" => "class Zlatedo\n  def self.go(kind = Array)\n    kind.define_method(:code) { 1 }\n  end\nend\n" }, "Zlatedo.go\n    create(attrs).tap(&:code)", "[]"],
  "dp" => ["late, a def by instance_method", { "app/models/zlatedp.rb" => "class Zlatedp\n  def self.go(kind = Array)\n    Array.define_method(:code, Array.instance_method(:size))\n  end\nend\n" }, "Zlatedp.go\n    create(attrs).tap(&:code)", "[]"],
  "dq" => ["late, attr by a parameter", { "app/models/zlatedq.rb" => "class Zlatedq\n  def self.go(kind = Array)\n    kind.attr_reader(:code)\n  end\nend\n" }, "Zlatedq.go\n    create(attrs).tap(&:code)", "[]"],
  "dr" => ["late, class_exec on a parameter", { "app/models/zlatedr.rb" => "class Zlatedr\n  def self.go(kind = Array)\n    kind.class_exec { attr_accessor :code }\n  end\nend\n" }, "Zlatedr.go\n    create(attrs).tap(&:code)", "[]"],
  "ds" => ["late, class << on a parameter's instance class", { "app/models/zlateds.rb" => "class Zlateds\n  def self.go(kind = Array)\n    [].class.class_eval { alias_method :code, :size }\n  end\nend\n" }, "Zlateds.go\n    create(attrs).tap(&:code)", "[]"],
  "dt" => ["late, a list with a collect of its own", { "app/models/zlatedt.rb" => "class Zlatedt\n  def self.go(kind = Array)\n    Struct.new(:code)\n  end\nend\n" }, "rows = attrs\n    rows.define_singleton_method(:collect) { |&_| Struct.new(:code).new(1) } if rows.is_a?(Array)\n    create(rows).tap(&:code)", "[]"],
  "du" => ["late, a list class with a collect of its own", { "app/models/zlatedu.rb" => "class Zlatedu\n  def self.go(kind = Array)\n    1\n  end\nend\n", "config/initializers/zz.rb" => "class Zother\n  def code = 1\nend\nclass Zlist < Array\n  def collect(&) = Zother.new\nend\n" }, "create(attrs).tap(&:code)", "Zlist.new"],
  "dv" => ["late, right beside one object's own", { "app/models/zlatedv.rb" => "class Zlatedv\n  def self.go(kind = Array)\n    Coupon.new.define_singleton_method(:code) { 1 }\n  end\nend\n" }, "Zlatedv.go\n    create(attrs).tap(&:code)", "right"],
  "mz" => ["right, asked", {}, ASK, "right"]
}.freeze
MADE = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
PICKED = WORDS.select { |word, _| ENV.fetch("ONLY", word).split(",").include?(word) || word == "mz" }.freeze
files = PICKED.values.map { _1[1] }.reduce({}, :merge)
appended = files.delete("append")
files["vendor/tracking/records.rb"] = "#{File.read("#{ENV.fetch("SHOP_FROM", "test/fixture/shop")}/vendor/tracking/records.rb")}#{appended}" if appended
SHOP = {
  "write" => files,
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", PICKED.map { |word, (_, _, body, _)| "  def self.zz#{word}(attrs)\n    #{body}\n  end\n" }.join + "\n"]]
}.freeze
CASES = PICKED.map { |word, (name, _, _, value)| ["#{word} #{name}", nil, value == "right" ? MADE : "[]", "Coupon.zz#{word}"] }.freeze

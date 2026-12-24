# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/open_splats"

# A call that hands on a list or a hash of a size its text does not show.
class OpenSplatsTest < Minitest::Test
  # The place of the diagnostic is written as «name».
  def unknown?(text, id, message)
    at = text.index("«")
    plain = text.delete("«»")
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: text[0...at].count("\n") + 1, column: at - (text[0...at].rindex("\n") || -1) - 1, severity: "error", id:,
                                     message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::OpenSplats.new(->(owner, kind, name) { [owner, kind, name] == ["Signed", :singleton, "call"] }) { plain }.unknown?(row)
  end

  def extra?(text) = unknown?(text, "Ruby::UnexpectedPositionalArgument", "Unexpected positional argument")
  def missing?(text) = unknown?(text, "Ruby::InsufficientKeywordArguments", "More keyword arguments are required: name, price")

  def test_a_list_that_may_be_empty
    ["def a(order, *rest) = title(order, «*rest»)\n", "def a(order, *) = title(order, «*»)\n", "title(«*parts.split»)\n", "rest = [1]\nrest.clear\ntitle(«*rest»)\n",
     "rest = [*parts]\ntitle(«*rest»)\n"].each { assert extra?(_1), _1 }
    ["title(1, «2», *rest)\n", "title(1, «*[2]»)\n", "def a\n  rest = [2]\n  title(1, «*rest»)\nend\n"].each { refute extra?(_1), _1 }
  end

  def test_a_hash_that_may_hold_the_keyword
    ["rows.map { |row| «new»(**row) }\n", "Item.«new»(1, **row)\n", "«Item».new(name: 1, **row)\n", "row = { name: 1, price: 2 }\n«new»(**row)\n",
     "row = { name: 1 }\nrow[:price] = 2\n«new»(**row)\n", "row = { name: 1, **more }\n«new»(**row)\n"].each { assert missing?(_1), _1 }
    ["«new»(row)\n", "«new»(name: 1)\n", "«new»(*rows)\n", "«new»(**{ name: 1 })\n", "row = { name: 1 }\n«new»(**row)\n", "«new»(other(**row))\n"].each { refute missing?(_1), _1 }
  end

  def forwarded?(text) = unknown?(text, "Ruby::IncompatibleArgumentForwarding", "Cannot forward arguments to `new`:")

  def test_what_the_callers_give_is_not_known
    ["class Export\n  def self.call(...) = new(«...»).call\nend\n", "class Signed\n  def call(...)\n    other(«...»)\n  end\nend\n",
     "module A\n  class Signed\n    class << self\n      def call(...) = new(«...»)\n    end\n  end\nend\n"].each { assert forwarded?(_1), _1 }
    ["class Signed\n  def self.call(...) = new(«...»).call\nend\n", "class Signed\n  class << self\n    def call(...) = new(«...»)\n  end\nend\n"].each { refute forwarded?(_1), _1 }
  end

  def test_the_check_keeps_what_the_text_shows
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/services/label_of.rb"), <<~RUBY)
        class LabelOf
          def title(order) = order
          def tag(order, name:) = [order, name]
          def right(order, *rest, **more) = [title(order, *rest), tag(order, **more)]
          def wrong_place(order, *rest) = title(order, 2, *rest)
          def wrong_list(order) = title(order, *[1])
          def wrong_hash(order) = tag(order, **{ nmae: 1 })
          def wrong_name(order, **more) = tga(order, **more)
          def self.call(...) = new(...).title(1)
          def initialize(order) = @order = order
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/label_of.rb")
      assert_equal [5, 6, 7, 8], out.lines.filter_map { Integer($1) if _1 =~ /label_of\.rb:(\d+):/ }.uniq, out + err
    end
  end
end

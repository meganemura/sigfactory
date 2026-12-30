# frozen_string_literal: true

require "test_helper"
require "sigfactory/asked_first"

# A call that the code makes only where the value said it answers it.
class AskedFirstTest < Minitest::Test
  # The place of the diagnostic is written as «name».
  def answered?(text)
    at = text.index("«")
    name = text[/«(.*?)»/, 1]
    plain = text.delete("«»")
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: text[0...at].count("\n") + 1, column: at - (text[0...at].rindex("\n") || -1) - 1, severity: "error",
                                     id: "Ruby::NoMethod", message: "Type `::Order` does not have method `#{name}`", model: nil, kind: nil, name: nil, nil_read: nil,
                                     suggestion: nil)
    Sigfactory::AskedFirst.new { plain }.answered?(row)
  end

  def test_the_value_said_it_answers
    ["def a(o) = o.respond_to?(:print) && o.«print»\n",
     "def a(o) = o.nil? || (o.respond_to?(\"print\") && o.ready? && o.«print»(1))\n",
     "def a(o)\n  o.«print» if o.respond_to?(:print)\nend\n",
     "def a(o) = o.respond_to?(:print) ? o.«print» : 1\n",
     "def a(o)\n  return unless o.respond_to?(:print) && o.ready?\n  [1].each { o.«print» }\nend\n",
     "def a(o)\n  if !o.respond_to?(:print) || o.blank?\n    raise \"no\"\n  end\n  o.«print»\nend\n",
     "def a(o)\n  o.respond_to?(:print) or return\n  o.«print»\nend\n",
     "def a = respond_to?(:print, true) && «print»\n",
     "def a = respond_to?(:print) && self.«print»\n",
     "Order.«print» if Order.respond_to?(:print)\n",
     "o = one\no.«print=»(1) if o.respond_to?(:print=)\n"].each { assert answered?(_1), _1 }
  end

  def test_the_value_did_not_say_so
    ["def a(o) = o.respond_to?(:print) && o.«pirnt»\n",
     "def a(o) = o.respond_to?(:print) || o.«print»\n",
     "def a(o, b) = o.respond_to?(:print) && b.«print»\n",
     "def a(o)\n  o.«print» unless o.respond_to?(:print)\nend\n",
     "def a(o) = o.respond_to?(:print) ? 1 : o.«print»\n",
     "def a(o)\n  return if o.respond_to?(:print)\n  o.«print»\nend\n",
     "def a(o)\n  puts unless o.respond_to?(:print)\n  o.«print»\nend\n",
     "def a(o)\n  return unless o.respond_to?(:print)\n  o = 1\n  o.«print»\nend\n",
     "def a(o)\n  [1].each { |o| o.«print» } if o.respond_to?(:print)\nend\n",
     "def a = respond_to?(:print) && [1].each { «print» }\n",
     "def a(o) = o.respond_to?(:print, true) && o.«print»\n",
     "def a(o, name) = o.respond_to?(name) && o.«print»\n",
     "def a = one.respond_to?(:print) && one.«print»\n",
     "def a(o)\n  return unless o.respond_to?(:print) || o.ready?\n  o.«print»\nend\n",
     "return unless respond_to?(:print)\ndef a = «print»\n"].each { refute answered?(_1), _1 }
  end

  # The place of the diagnostic is written as «name».
  def found?(text)
    before = text[0...text.index("«")]
    plain = text.delete("«»")
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: before.count("\n") + 1, column: before.lines.last.to_s.delete_suffix("\n").size, severity: "warning", id: "Ruby::UnknownConstant",
                                     message: "Cannot find the declaration of constant: `#{text[/«(.*?)»/, 1]}`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    row = row.with(column: 0) if before.end_with?("\n") || before.empty?
    Sigfactory::AskedFirst.new { plain }.found?(row)
  end

  def test_the_code_asked_whether_the_constant_is_there
    ["def a\n  «Tracker».run if defined?(Tracker)\nend\n",
     "def a\n  «Tracker».run if defined?(::Tracker)\nend\n",
     "def a\n  ::«Tracker».run if defined?(::Tracker)\nend\n",
     "def a\n  return unless defined?(Tracker)\n  [1].each { «Tracker».run }\nend\n",
     "def a = defined?(Tracker) && «Tracker».run\n",
     "def a = !defined?(Tracker) || «Tracker».run\n",
     "def a = defined?(Tracker::Client) ? «Tracker».run : nil\n",
     "def a = defined?(Tracker::Client) ? Tracker::«Client».run : nil\n",
     "if defined?(Tracker)\n  class A\n    def a = «Tracker».run\n  end\nend\n"].each { assert found?(_1), _1 }
    ["def a\n  «Tracker».run unless defined?(Tracker)\nend\n",
     "def a\n  «Trackr».run if defined?(Tracker)\nend\n",
     "def a\n  Tracker::«Client».run if defined?(Tracker)\nend\n",
     "def a\n  Other::«Client».run if defined?(Client)\nend\n",
     "def a\n  ::«Tracker».run if defined?(Tracker)\nend\n",
     "def a\n  puts if defined?(Tracker)\n  «Tracker».run\nend\n",
     "def a = defined?(TrackerTwo) && «Tracker».run\n",
     "def a = defined?(@tracker) && «Tracker».run\n",
     "def a = defined?(Tracker) || «Tracker».run\n"].each { refute found?(_1), _1 }
  end

  def test_the_check_asks
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "app/services/label_of.rb")
      text = <<~RUBY
        class LabelOf
          def right(id)
            order = Order.find(id)
            order.print_label if order.respond_to?(:print_label)
          end
          def wrong(id)
            order = Order.find(id)
            order.print_lable if order.respond_to?(:print_label)
          end
        end
      RUBY
      File.write(path, text)
      read = lambda do
        _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/label_of.rb")
        assert_includes out + err, "label_of.rb"
        out.lines.filter_map { Integer($1) if _1 =~ /label_of\.rb:(\d+):/ }.uniq
      end
      assert_equal [8], read.call
      File.write(path, text.sub("class LabelOf\n", "class LabelOf\n  def respond_to?(*) = true\n"))
      assert_equal [5, 9], read.call
    end
  end
end

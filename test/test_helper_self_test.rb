# frozen_string_literal: true

require "test_helper"

# What self is in a helper module that the tests define and mix into their
# classes: the rule on texts alone, and the check of a booted shop.
class TestHelperSelfTest < Minitest::Test
  Reading = Sigfactory::TestHelperSelf

  # Each test class, with what stands above it.
  ABOVE = { "Case" => [], "PageTest" => %w[Pages Case], "MailTest" => %w[Mails Case], "CartTest" => %w[Pages Case] }.freeze
  HELPER = "module Entry\n  def sign_in(customer)\n    post \"/session\", customer\n  end\nend\n"
  EVERY = "Case"

  # The classes whose common ground is self in the def, by the def's name.
  def selves(texts, helper: HELPER, holders: ABOVE.keys, others: [], called: [])
    known = Reading::Known.new(
      held: ->(name) { name == "Entry" || name == "Exit" ? holders : [] },
      below: ->(held, from) { held.select { _1 == from || ABOVE.fetch(_1).include?(from) } },
      common: ->(classes, _) { classes.include?("Case") ? EVERY : classes.uniq.sort.join(" ") },
      called: ->(_, name) { called.include?(name) },
      above: ->(name) { [name, *ABOVE.fetch(name)] },
      ahead: ->(held, name) { [held, *ABOVE.fetch(held)].take_while { _1 != name } - ["Case"] }
    )
    files = { "test/entry.rb" => helper, "test/case.rb" => "class Case\n  include Entry\nend\n" }
    files.merge!(texts.is_a?(Hash) ? texts : { "test/page_test.rb" => texts })
    Reading.notes(files, others, known).to_h { [_1.method, _1.type] }
  end

  def test_self_is_what_the_callers_have_in_common
    page = "class PageTest < Case\n  test(\"a\") { sign_in(1) }\nend\n"
    assert_equal({ "sign_in" => "PageTest" }, selves(page))
    assert_equal({ "sign_in" => "CartTest PageTest" }, selves({ "test/a.rb" => page, "test/b.rb" => "class CartTest < Case\n  def go = self.sign_in(1)\nend\n" }))
    assert_equal({ "sign_in" => "MailTest PageTest" }, selves({ "test/a.rb" => page, "test/b.rb" => "class MailTest < Case\n  setup :sign_in\nend\n" }))
    assert_equal({ "sign_in" => "PageTest" }, selves("class PageTest < Case\n  def sign_in(one) = super\nend\n"), "a def ahead of it that calls it")
    assert_equal({ "sign_in" => EVERY }, selves("class PageTest < Case\nend\n"), "nothing calls it")
    assert_equal({ "sign_in" => EVERY }, selves("class Case\n  setup { sign_in(1) }\nend\n"))
  end

  def test_the_defs_of_the_modules_call_on_the_same_object
    helper = "module Entry\n  def sign_in(customer) = visit(customer)\n  def enter\n    sign_in(1)\n  end\n  def visit(one)\n    get one\n  end\nend\n"
    calls = "class PageTest < Case\n  test(\"a\") { enter }\nend\nclass MailTest < Case\n  test(\"a\") { visit(1) }\nend\n"
    assert_equal({ "enter" => "PageTest", "visit" => "MailTest PageTest" }, selves(calls, helper: helper))
  end

  # Code that may run sign_in on any of the classes.
  def test_a_mention_the_text_does_not_follow_counts_every_class
    ["session.sign_in(1)", "other.setup(:sign_in)", "send(name, 1)", "other.public_send(name, 1)", "method(name).call(1)", "[self].each(&name)", "other.instance_eval { sign_in(1) }",
     "Class.new(Case) { sign_in(1) }", "eval(text)", "eval(\"sign_in(1)\")", "{ to: :sign_in }", "alias enter sign_in", "def self.go = sign_in(1)", "class << self; sign_in(1); end", "define_method(:go) { sign_in(1) }"].each do |line|
      expected = line.start_with?("send(name", "method(name") ? "PageTest" : EVERY
      assert_equal({ "sign_in" => expected }, selves("class PageTest < Case\n  test(\"a\") { sign_in(1) }\n  #{line}\nend\n"), line)
    end
    page = "class PageTest < Case\n  test(\"a\") { sign_in(1) }\nend\n"
    ["def go = sign_in(1)", "RSpec.shared_examples(\"a\") { sign_in(1) }", "RSpec.configure { |config| config.before { sign_in(1) } }"].each { assert_equal({ "sign_in" => EVERY }, selves("#{_1}\n#{page}"), _1) }
    assert_equal({ "sign_in" => EVERY }, selves(page, called: ["sign_in"]))
    assert_equal({ "test_a" => EVERY }, selves("class PageTest < Case\n  def go = test_a\nend\n", helper: "module Entry\n  def test_a\n    get 1\n  end\nend\n"))
  end

  # The browser tests sign in with a def of their own, which Ruby finds first.
  def test_a_class_with_a_def_of_its_own_ahead_is_no_caller
    page = "class PageTest < Case\n  test(\"a\") { sign_in(1) }\nend\n"
    mail = "class MailTest < Case\n  test(\"a\") { sign_in(1) }\nend\n"
    own = ->(body) { selves({ "test/a.rb" => page, "test/b.rb" => mail, "test/c.rb" => "module Mails\n#{body}\nend\n" })["sign_in"] }
    assert_equal "PageTest", selves({ "test/a.rb" => page, "test/b.rb" => mail.sub("test(", "def sign_in(one) = one\n  test(") })["sign_in"]
    assert_equal "PageTest", own.call("def sign_in(one) = one")
    assert_equal "MailTest PageTest", own.call("def sign_in(one) = super")
    assert_equal "MailTest PageTest", own.call("def self.sign_in(one) = one")
    assert_equal "MailTest PageTest", own.call("def sign_in(one) = one if ENV[\"OWN\"]")
    assert_equal EVERY, own.call("def sign_in(one) = one\nremove_method :sign_in")
  end

  # A call that does not run on a class that holds the module.
  def test_other_code_is_no_caller
    page = "class PageTest < Case\n  test(\"a\") { sign_in(1) }\nend\n"
    ["class Robot\n  def go = sign_in(1) * 2\nend\n", "sign_in(1)\n", "class MailTest < Case\n  test(\"sign in\") { Vips.public_send(name) }\nend\n"].each { assert_equal({ "sign_in" => "PageTest" }, selves("#{page}#{_1}"), _1) }
  end

  def test_a_module_handed_to_other_code_gets_no_note
    ["class PageTest < Case\n  extend Entry\nend", "helper Entry", "Entry.new", "Object.include(Entry)", "Object.include Entry", "PageTest.send(:include, Entry)", "mix(\"Entry\")",
     "RSpec.configure { |config| config.extend Entry }", "RSpec.configure { |config| config.include Entry, js: true }", "RSpec.configure { |config| config.include Entry, :js }",
     "class PageTest < Case\n  def go = singleton_class.include(Entry)\nend", "Class.new { include Entry }"].each { assert_empty selves("#{_1}\n"), _1 }
    assert_empty selves("module Exit\n  include Entry\nend\nObject.include(Exit)\n"), "through another module"
    assert_empty selves("", others: ["Case.include Entry"])
    assert_empty selves("", holders: [])
    ["Case.include Entry", "RSpec.configure { |config| config.include Entry }", "RSpec.configure { |config| config.include Entry, type: :feature }", "class PageTest < Case\n  include Entry\nend", "module Exit\n  include Entry\nend"].each do |line|
      assert_equal({ "sign_in" => EVERY }, selves("#{line}\n"), line)
    end
  end

  def test_the_check_reads_the_helpers_of_the_shops_tests
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      File.write(File.join(dir, "test/support/entry.rb"), <<~RUBY)
        module Entry
          def sign_in(customer)
            post order_url(1), params: { email: customer.email }
            pots order_url(1)
          end

          def both
            assert_equal 1, 1
            get order_path(1)
          end
        end
      RUBY
      File.write(File.join(dir, "test/entry_test.rb"), <<~RUBY)
        require "test_helper"

        class ActiveSupport::TestCase
          include Entry
        end

        class PagesTest < ActionDispatch::IntegrationTest
          test("a") { sign_in(Customer.first!) }
          test("b") { both }
        end

        class MorePagesTest < ActionDispatch::IntegrationTest
          setup { sign_in(Customer.first!) }
        end

        class OrdersTest < ActiveSupport::TestCase
          test("a") { both }
        end

        module OwnEntry
          def sign_in(customer) = customer
        end

        class BrowserTest < ActiveSupport::TestCase
          include OwnEntry
        end

        class MenuBrowserTest < BrowserTest
          test("a") { sign_in(Customer.first!) }
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test")
      found = out.lines.grep(/does not have method/).map { "#{_1[%r{\A[^:]+:\d+}]} #{_1[/method `(\w+)`/, 1]}" }
      assert_equal ["test/support/entry.rb:4 pots", "test/support/entry.rb:9 get", "test/support/entry.rb:9 order_path"], found, out + err
    end
  end
end

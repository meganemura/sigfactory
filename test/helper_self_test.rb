# frozen_string_literal: true

require_relative "test_helper"

# What self is in a view helper that a class includes too: the rule on
# texts alone, and the check of a booted shop whose mailer includes one.
class HelperSelfTest < Minitest::Test
  Reading = Sigfactory::HelperSelf
  VIEW = "::ActionView::Base & ::PriceHelper"
  BOTH = "::OrdersController | (#{VIEW})"

  HELPER = <<~RUBY
    module PriceHelper
      def price_tag(cents)
        content_tag(:b, cents)
      end
    end
  RUBY

  TEMPLATE = "@output_buffer.safe_append='<b class=\"price_tag\">';@output_buffer.append=( price_tag(3) );@output_buffer"

  # The type of self in each def of the helper, by name.
  def selves(ruby = {}, helper: HELPER, views: { "app/views/a.html.erb" => TEMPLATE }, others: {}, unread: [], routes: [], called: [], holders: ["OrdersController"], arity: ["req"])
    parameters = arity.map { Sigfactory::Facts::Parameter.new(kind: _1, name: "cents") }
    mixed = Reading::Mixed.new(
      name: "PriceHelper", view: VIEW, holders:, mixers: Set["OrdersController", "PaidController"],
      methods: Prism.parse(helper).value.statements.body.first.body.body.grep(Prism::DefNode).to_h { [_1.name.to_s, parameters] },
      selves: Set["OrdersController", "PaidController", "ApplicationController"], called: called.to_set
    )
    texts = Reading::Texts.new(checked: { "app/helpers/price_helper.rb" => helper, **ruby }, others:, views:, unread:)
    known = %w[OrdersController PaidController ApplicationController Order PriceHelper LineHelper Gem::Builder]
    Reading.notes([mixed], texts, routes, Set["LineHelper"], ->(name) { known.include?(name) }).to_h { [_1.method, _1.type] }
  end

  def in_controller(line, name = "OrdersController") = { "app/controllers/c.rb" => "class #{name}\n  include PriceHelper\n  #{line}\nend\n" }

  def test_a_def_that_only_views_name_runs_in_a_view
    assert_equal({ "price_tag" => VIEW }, selves(in_controller("def show = render")))
    assert_equal({ "price_tag" => VIEW }, selves({ "app/helpers/line_helper.rb" => "module LineHelper\n  def line = price_tag(1)\nend\n" }))
    # A keyword's name, a longer name, and a path are no mention.
    assert_equal({ "price_tag" => VIEW }, selves(in_controller("def show = render(\"orders/price_tag\", price_tag: 1, x: :price_tags)")))
  end

  # Each line may run price_tag on the controller, where content_tag fails.
  def test_a_def_that_code_on_the_class_may_reach_runs_in_both
    [
      "def show = price_tag(1)", "def show = self.price_tag(1)", "def show = @other.price_tag(1)", "def show = @other&.price_tag(1)",
      "before_action :price_tag", "before_action \"price_tag\"", "def show = send(:price_tag, 1)", "def show = send(params[:x], 1)",
      "def show = public_send(name, *list)", "def show = method(name).call(1)", "def show = [self].each(&name)",
      "def show(name = :x) = [self].each(&name)", "def show = [self, 1].inject(name)", "def show = eval(\"price_tag(1)\")", "def show = eval(text)",
      "alias shown price_tag", "alias_method :shown, :price_tag", "def price_tag(cents) = super", "helper_method :price_tag",
      "def self.show = price_tag(1)", "price_tag(1)", "def show = { price_tag: }", "def show = send(:send, name, 1)",
      "def show = view_context.instance_exec { price_tag(1) }", "def show = try(name, 1)",
      # A string that runs as Ruby may spell a name in parts, with an
      # escape, or by a call that computes it.
      "def show(name = \"price\") = eval(\"\#{name}_tag(1)\")", "def show(name) = instance_eval(\"\#{name}(1)\")", "def show = eval(\"price\\x5ftag(1)\")",
      "def show = instance_eval(\"send(name, 1)\")", "def show = eval(\"[self].each(&name)\")", "def show = eval(\"eval(name)\")", "def show = eval(\"price_tag(\")",
      "class_eval \"def show = price_tag(1)\"", "def show = binding.eval(\"price_tag(1)\")", "def show = ERB.new(\"<%= price_tag(1) %>\").result(binding)", "def show = ERB.new(text).result(binding)",
      "alias run send\n  def show = run(name, 1)", "alias_method :run, :send\n  def show = run(name, 1)", "def show = to_enum(name, 1).to_a", "def show = [self].map(&name.to_proc)", "delegate(*NAMES, to: :self)"
    ].each { |line| assert_equal({ "price_tag" => BOTH }, selves(in_controller(line)), line) }
  end

  def test_a_name_from_outside_the_ruby_of_the_app_may_reach_the_class
    route = Sigfactory::Facts::Route.new(lines: 1, path: "config/routes.rb", line: 1, controller: "::OrdersController", action: "price_tag", reason: nil, answer: "method")
    assert_equal({ "price_tag" => BOTH }, selves(routes: [route]))
    assert_equal({ "price_tag" => BOTH }, selves(routes: [route.with(action: "show", reason: "the action is not fixed")]))
    assert_equal({ "price_tag" => VIEW }, selves(routes: [route.with(action: "show")]))
    assert_equal({ "price_tag" => BOTH }, selves(called: ["price_tag"]))
    assert_equal({ "price_tag" => BOTH }, selves(unread: ["= controller.price_tag(1)"]))
    assert_equal({ "price_tag" => BOTH }, selves(others: { "lib/tasks/a.rake" => "OrdersController.new.price_tag(1)" }))
    assert_equal({ "price_tag" => BOTH }, selves({ "app/models/order.rb" => "class Order\n  def show(on) = on.price_tag(1)\nend\n" }))
  end

  def test_a_view_that_calls_on_its_controller_reaches_the_class
    ["controller.price_tag(1)", "controller.instance_eval { price_tag(1) }", "controller.send(name, 1)", "[controller].each(&:price_tag)"].each do |line|
      assert_equal({ "price_tag" => BOTH }, selves(views: { "app/views/a.html.erb" => line }), line)
    end
    # A computed name in a view runs on the view.
    assert_equal({ "price_tag" => VIEW }, selves(views: { "app/views/a.html.erb" => "send(name, 1)" }))
  end

  # Handed on by its name, an evaluator may run any code on any object, and
  # so may one whose block or whose code stands elsewhere.
  def test_an_evaluator_the_text_hands_on_may_reach_any_name
    ["def show = public_send(:instance_eval, \"price\\x5ftag(1)\")", "def show = method(:instance_eval).call(\"price\\x5ftag(1)\")", "alias run instance_eval", "alias_method \"run\", \"instance_eval\"",
     "def show = [self].map(&:instance_eval)", "def show(code) = instance_eval(&code)", "def show(code) = RubyVM::InstructionSequence.compile(code).eval", "def show(code) = ERB.method(:new).call(code)", "MAKER = ERB",
     "def show(code) = method(:eval).to_proc.call(code)"].each do |line|
      assert_equal({ "price_tag" => BOTH }, selves(in_controller(line)), line)
    end
    ["controller.public_send(:instance_exec) { price_tag(1) }", "controller.define_singleton_method(:show) { price_tag(1) }"].each do |line|
      assert_equal({ "price_tag" => BOTH }, selves(views: { "app/views/a.html.erb" => line }), line)
    end
    # The escapes of ERB and a block handed on elsewhere run no code.
    ["def show = ERB::Util.html_escape(\"x\")", "def show(&block) = [1].each(&block)", "def show = Order.class_eval { total }"].each do |line|
      assert_equal({ "price_tag" => VIEW }, selves(in_controller(line)), line)
    end
  end

  # A call by a computed name counts only where it may land on the class
  # and hands as many arguments as the method takes.
  def test_a_computed_name_that_cannot_reach_the_method_leaves_it_to_the_view
    assert_equal({ "price_tag" => VIEW }, selves(in_controller("def show = send(name)")))
    assert_equal({ "price_tag" => VIEW }, selves({ "app/models/order.rb" => "class Order\n  def show(name) = send(name, 1)\nend\n" }))
    assert_equal({ "price_tag" => BOTH }, selves({ "app/models/order.rb" => "class Order\n  def show(on, name) = on.send(name, 1)\nend\n" }))
    assert_equal({ "price_tag" => BOTH }, selves({ "app/controllers/a.rb" => "class ApplicationController\n  def show(name) = send(name, 1)\nend\n" }))
    # A block the def takes, and a lambda, are no names.
    assert_equal({ "price_tag" => VIEW }, selves(in_controller("def show(&block) = [1].each(&block)")))
    assert_equal({ "price_tag" => VIEW }, selves(in_controller("def show\n    twice = ->(x) { x * 2 }\n    [1].map(&twice)\n  end")))
    # A string that spells its calls reaches what it spells.
    assert_equal({ "price_tag" => VIEW }, selves(in_controller("def show = eval(\"total_tag(1)\")")))
    assert_equal({ "price_tag" => BOTH }, selves(in_controller("def show(&block)\n    block = :x\n    [1].each(&block)\n  end")))
  end

  def test_a_def_that_a_reached_def_calls_is_reached_too
    helper = <<~RUBY
      module PriceHelper
        def price_tag(cents)
          bold(cents)
        end

        def bold(cents)
          content_tag(:b, cents)
        end

        def apart(cents)
          bold(cents)
        end
      end
    RUBY
    assert_equal({ "price_tag" => VIEW, "bold" => VIEW, "apart" => VIEW }, selves(helper:))
    assert_equal({ "price_tag" => BOTH, "bold" => BOTH, "apart" => VIEW }, selves(in_controller("def show = price_tag(1)"), helper:))
  end

  # Who else holds the module is not known, so its defs keep their self.
  def test_a_module_the_texts_hand_on_gets_no_note
    [
      "OTHERS = [PriceHelper]", "def show(on) = on.extend(PriceHelper)", "def show = PriceHelper.instance_method(:x)", "extend PriceHelper",
      "def show = Class.new { include PriceHelper }", "def show = PriceHelper.class_eval { 1 }", "MODULE = \"PriceHelper\"", "def show = include(PriceHelper)"
    ].each { |line| assert_empty selves(in_controller(line)), line }
    assert_empty selves({ "lib/a.rb" => "class Unread\n  include PriceHelper\nend\n" })
    assert_empty selves(helper: HELPER.sub("module PriceHelper", "module PriceHelper\n  extend self"))
    assert_empty selves(helper: HELPER.sub("module PriceHelper", "module PriceHelper\n  module_function"))
    assert_empty selves(others: { "test/a_test.rb" => "class ATest\n  include PriceHelper\nend\n" })
    assert_equal({ "price_tag" => VIEW }, selves(in_controller("def show = PriceHelper::LIMIT + PriceHelper.limit\n  helper PriceHelper")))
  end

  def test_a_class_the_text_mixes_the_module_into_holds_it
    helper = "#{HELPER}\nGem::Builder.prepend PriceHelper\n"
    assert_equal({ "price_tag" => VIEW }, selves(helper:))
    both = "(::Gem::Builder & ::PriceHelper) | (#{VIEW})"
    assert_equal({ "price_tag" => both }, selves({ "app/models/order.rb" => "class Order\n  def show(on) = on.price_tag(1)\nend\n" }, helper:, holders: []))
    assert_empty selves(helper: "#{HELPER}\nGem::Unknown.prepend PriceHelper\n")
    # No class that holds it is known.
    assert_empty selves(holders: [])
  end

  # A test calls a helper on a view of its own and runs in no request.
  def test_the_calls_of_a_test_reach_no_class_of_the_app
    text = "RSpec.describe PriceHelper do\n  it(\"price_tag\") { helper.price_tag(1) }\nend\n"
    assert_equal({ "price_tag" => VIEW }, selves(others: { "spec/helpers/price_helper_spec.rb" => text }))
  end

  # The mailer includes the helper its views mix in. link_to fails on the
  # mailer, order_url works on both.
  def test_a_check_keeps_the_calls_that_fail_on_the_class
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      write(dir, "app/helpers/cents_helper.rb", "module CentsHelper\n  def in_cents(euros) = (euros * 100).to_s\nend\n")
      write(dir, "app/helpers/money_helper.rb", <<~RUBY)
        module MoneyHelper
          include CentsHelper

          def amount(cents) = format("%d cents", cents)

          def only_in_views(order)
            link_to(only_through_views, order_url(order))
          end

          def only_through_views
            tag.b(tracking_line(1))
          end

          def in_both(order)
            link_to("Order", order_url(order))
          end

          def through_both
            content_tag(:b, "x")
          end

          def in_neither
            link_too("x")
          end

          def in_a_string(value)
            content_tag(:b, value)
          end
        end
      RUBY
      mailer = File.read(File.join(dir, "app/mailers/receipt_mailer.rb"))
      write(dir, "app/mailers/receipt_mailer.rb", mailer.sub("  include OrderMention\n", "  include OrderMention\n  include MoneyHelper\n").sub("  private\n", "  def note(order)\n    headers[\"X-Note\"] = in_both(order) + through_both\n  end\n\n  private\n"))
      write(dir, "app/views/receipt_mailer/receipt.html.erb", "<%= only_in_views(1) %><%= in_both(1) %>\n")
      assert_equal [0, ""], Shop.sigfactory(dir, "rbs").values_at(0, 2)
      # The interface repeats no method of a module the helper includes.
      written = File.read(File.join(dir, "sig/sigfactory/money_helper.rbs"))
      assert_includes written, "interface ::MoneyHelper::_View\n"
      refute_includes written, "in_cents"
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/helpers/money_helper.rb")
      assert_equal "3 diagnostics\n", err
      both = "(::ReceiptMailer | (VIEW))"
      found = out.lines.grep(/money_helper/).map { _1.chomp.gsub("::ActionView::Base & ::Sigfactory::RoutePathHelpers & ::Sigfactory::RouteUrlHelpers & ::Sigfactory::RoutePolymorphicHelpers & ::Sigfactory::RouteMountedHelpers & ::MoneyHelper & ::MoneyHelper::_View", "VIEW") }
      assert_equal [
        "app/helpers/money_helper.rb:15:4: [error] Type `#{both}` does not have method `link_to`",
        "app/helpers/money_helper.rb:19:4: [error] Type `#{both}` does not have method `content_tag`",
        "app/helpers/money_helper.rb:23:4: [error] Type `(VIEW)` does not have method `link_too`"
      ], found

      # A string that spells the name in parts may reach the def.
      write(dir, "app/mailers/spelled_mailer.rb", "class SpelledMailer < ReceiptMailer\n  def spelled(name = \"in_a\") = instance_eval(\"\#{name}_string(1)\")\nend\n")
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/helpers/money_helper.rb")
      assert_includes out, "app/helpers/money_helper.rb:27:4: [error] Type `(::ReceiptMailer | "
    end
  end

  # A gem's helper module may include a module of Action View again. The
  # view answers with the one ActionView::Base holds, whose signature may
  # give a type, so the interface of a helper repeats none of it. What an
  # app's own helper module defines under such a name is in front, and stays.
  def test_the_interface_of_a_helper_repeats_no_module_the_view_class_holds
    interface = lambda do |own|
      shop = Shop.facts
      given = shop.views.map { _1.with(helpers: _1.helpers + ["ActionView::Helpers::TagHelper"]) }
      namespaces = shop.namespaces.map { _1.name == "ReceiptsHelper" ? _1.with(defined_methods: _1.defined_methods + own) : _1 }
      written = Sigfactory::Signatures.of(shop.with(views: given, namespaces:), Shop.declarations, Shop.outlines)
      written.fetch("money_helper.rbs")[/^ *interface ::MoneyHelper::_View\n.*?^ *end/m].to_s
    end
    refute_match(/def (?:tag|content_tag):/, interface.([]))
    tag = Sigfactory::Facts::Method.new(name: "tag", singleton: false, visibility: "public", parameters: [])
    assert_match(/def tag: ()/, interface.([tag]))
    refute_match(/def content_tag:/, interface.([tag]))
  end

  # The signatures say that the classes which hold a helper are all that its
  # interface stands for, and only where the texts show that nothing else runs
  # its methods: a tool renames a method of a view on that word.
  def test_the_interface_of_a_helper_says_when_the_views_alone_stand_behind_it
    page = Sigfactory::Facts::Template.new(default_render: [], path: "app/views/receipt_mailer/receipt.html.erb", handler: "erb", format: "html", owner: "::ReceiptMailer", owners: ["::ReceiptMailer"], rendered_by: nil, locals: nil,
                                            undeclared_locals: nil, streamed: nil, unrendered: nil, code: "amount(1)", unread: nil)
    shop = Shop.facts.with(templates: [page])
    test = Sigfactory::Outline.of("class MoneyHelperTest < ActionView::TestCase\nend\n")
    marked = lambda do |found = nil, facts: shop, outlines: []|
      written = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines + outlines, [], Sigfactory::Results::NONE, written: found ? { Sigfactory::ViewHolders::KEY => found } : {})
      written.fetch("money_helper.rbs").include?("%a{implemented_by_includers}\ninterface ::MoneyHelper::_View\n")
    end
    assert marked.()
    assert marked.("Order<OtherHelper other_line")
    refute marked.("Order<MoneyHelper")
    refute marked.("*<MoneyHelper")
    refute marked.("*<*")
    refute marked.("total_line")
    assert marked.("MoneyHelperTest<MoneyHelper", outlines: test)
    holding = Sigfactory::Outline.of("class Late\n  include MoneyHelper\nend\n")
    assert marked.("::Late<MoneyHelper", outlines: holding)
    refute marked.("::Late<MoneyHelper")
    refute marked.("MoneyHelperTest<MoneyHelper")
    # A last name that two classes have does not say which of them it is.
    twice = Sigfactory::Outline.of("module Old\n  class MoneyHelperTest\n  end\nend\n")
    refute marked.("MoneyHelperTest<MoneyHelper", outlines: test + twice)

    patch = shop.namespaces.find { _1.name == "ReceiptsHelper" }.with(name: "ActionController::Base", kind: "class", self_type: nil)
    %i[includes prepends extends].each do |way|
      refute marked.(facts: shop.with(patches: [patch.with(way => ["MoneyHelper"])])), way
    end
  end

  # What the texts show to hold a helper of a view beside the views.
  def test_what_else_may_hold_a_helper_of_a_view
    shop = Shop.facts
    found = lambda do |text, ran: Set.new|
      texts = { "lib/late.rb" => text }
      definitions = Sigfactory::Redefined.definitions(texts)
      boot = Sigfactory::ClosedWorld.boot(texts, [], definitions)
      mixed = Sigfactory::ClosedWorld.mixins_later(texts, ran:, held: Set.new, boot:)
      Sigfactory::ViewHolders.found(shop, texts, mixed:, rebound: Sigfactory::ClosedWorld.rebound(texts), definitions:, ran:, helped: Sigfactory::ViewWrites.place(texts, ran:, hosted: Set.new))
    end
    ["self.class.helper(Loud)", "ApplicationController.helper(Loud)", "ApplicationController.helper(:loud)", "self.class.helper_method(:total_line)"].each do |line|
      text = "class Late < ApplicationController\n  def grow = #{line}\nend\n"
      assert_equal ["*<*"], found.(text), line
      assert_equal ["*<*"], found.(text, ran: Set["lib/late.rb"]), line
    end
    assert_empty found.("class Late < ApplicationController\n  helper Loud\nend\n", ran: Set["lib/late.rb"])
    assert_empty found.("class Late\n  def price = 1\n  include Comparable\nend\n")
    assert_equal ["::Late<MoneyHelper"], found.("class Late\n  include MoneyHelper\nend\n")
    assert_includes found.("class Late\n  prepend MoneyHelper\nend\n"), "*<MoneyHelper"
    assert_includes found.("class Late\n  include MoneyHelper if ENV[\"LATE\"]\nend\n"), "*<MoneyHelper"
    assert_includes found.("Late.include(MoneyHelper)\n"), "Late<MoneyHelper"
    assert_includes found.("Class.new { include MoneyHelper }\n"), "*<MoneyHelper"
    assert_includes found.("def grow(object) = object.extend(MoneyHelper)\n"), "*<MoneyHelper"
    assert_equal ["*<*"], found.("def grow(object, mod) = object.extend(mod)\n")
    assert_includes found.("MoneyHelper.instance_method(:total_line).bind_call(self)\n"), "*<MoneyHelper"
    assert_equal ["total_line"], found.("class Late\n  def total_line(cents) = cents\nend\n")
    assert_empty found.("class Late\n  def total_line(cents) = cents\nend\n", ran: Set["lib/late.rb"])

    # What a file of the boot holds outside the statements of its classes may
    # run later, or ran on an object that the facts do not list.
    booted = ->(text) { found.(text, ran: Set["lib/late.rb"]) }
    loud = shop.namespaces.find { _1.name == "ReceiptsHelper" }.with(name: "Loud", self_type: nil)
    quiet = shop
    shop = shop.with(namespaces: shop.namespaces + [loud])
    ["class Late\n  include MoneyHelper\n  include Loud\nend\n", "class Late\n  private def total_line(cents) = cents\nend\n", "class Late\n  def size = MoneyHelper.amount(1)\nend\n", "module MoneyHelper\n  def other = MoneyHelper.name\nend\n"].each { assert_empty booted.(_1), _1 }
    ["view_context.extend(Loud)", "ActionView::Base.prepend(Loud)", "MoneyHelper.prepend(Loud)", "MoneyHelper.include(Loud)", "view.singleton_class.send(:include, Loud)", "view.define_singleton_method(:total_line) { 1 }", "def view.total_line(cents) = cents"].each do |line|
      assert_includes booted.("class Late\n  def grow(view)\n    #{line}\n  end\nend\n"), "total_line", line
    end
    shop = quiet
    {
      "an object that a body extends" => "class Late\n  TOOL = Receipt.new.extend(MoneyHelper)\nend\n",
      "an object that a block extends" => "Rails.application.config.to_prepare { TOOL = Receipt.new.extend(MoneyHelper) }\n",
      "a copy by a refinement" => "module Late\n  refine(Receipt) { import_methods MoneyHelper }\nend\n",
      "a copy of one method" => "class Late\n  define_method(:amount, MoneyHelper.instance_method(:amount))\nend\n",
      "another name" => "class Late\n  Money = MoneyHelper\n  include Money\nend\n",
      "a list" => "class Late\n  [MoneyHelper].each { |one| include one }\nend\n",
      "a name as a text" => "class Late\n  define_method(:amount, \"MoneyHelper\".constantize.instance_method(:amount))\nend\n",
      "the module through a method" => "class Late\n  MoneyHelper.then { |one| include one }\nend\n",
      "a module that holds it" => "module Kit\n  include MoneyHelper\nend\nclass Late\n  TOOL = Receipt.new.extend(Kit)\nend\n",
      "another name for one that holds it" => "module Kit\n  include MoneyHelper\nend\nclass Late\n  Tools = Kit\n  include Tools\nend\n"
    }.each do |label, text|
      assert_includes [["*<*"], ["*<MoneyHelper"]], found.(text).grep(/\A\*</).first(1), label
      kit = text.include?("module Kit") ? [loud.with(name: "Kit", includes: ["MoneyHelper"], defined_methods: [])] : []
      shop = quiet.with(namespaces: quiet.namespaces + kit)
      assert_includes [["*<*"], ["*<MoneyHelper"]], booted.(text).grep(/\A\*</).first(1), label
      shop = quiet
    end

    # A method that the class takes from the app's own code stands ahead of a view's.
    concern = shop.namespaces.find { _1.name == "ReceiptsHelper" }.with(name: "Totals", self_type: nil)
    base = shop.namespaces.find { _1.name == "ReceiptsHelper" }.with(name: "Ledger", kind: "class", self_type: nil, includes: ["Totals"], defined_methods: [])
    shop = shop.with(namespaces: shop.namespaces + [concern, base])
    assert_includes found.("class LateTest < ActionView::TestCase\n  include Totals\nend\n"), "total_line"
    assert_includes found.("class Late < Ledger\n  include MoneyHelper\nend\n"), "total_line"
    assert_includes found.("module Kit\n  include MoneyHelper\nend\nclass Near\n  include Kit\nend\nclass Late < Near\n  include Totals\nend\n"), "total_line"
    assert_includes found.("class LateTest < ActiveSupport::TestCase\n  include Totals\nend\nclass ActiveSupport::TestCase\n  include MoneyHelper\nend\n"), "total_line"
    holder = base.with(name: "Booted", includes: ["MoneyHelper"])
    shop = shop.with(namespaces: shop.namespaces + [holder])
    assert_includes found.("class Late < Booted\n  include Totals\nend\n"), "total_line"
    # An object that holds no helper answers no call of one.
    assert_empty found.("class Late < Ledger\nend\n")
    assert_empty found.("class LateTest < ActiveSupport::TestCase\n  include Totals\nend\n")
    %w[ActiveSupport::TestCase ActionDispatch::IntegrationTest].each do |above|
      own = "class LateTest < #{above}\n  def total_line(cents) = cents\nend\n"
      assert_empty found.(own)
      assert_includes found.("#{own}class LateTest\n  include MoneyHelper\nend\n"), "total_line"
      assert_includes found.("#{own}class BelowTest < LateTest\nend\n"), "total_line"
      assert_includes found.("#{own}class #{above}\n  include MoneyHelper\nend\n"), "total_line"
    end
    # Another class of the same last name, as Ledger::Base beside ActionView::Base, brings nothing.
    shop = shop.with(namespaces: shop.namespaces + [concern.with(name: "Ledger::Base", kind: "class")])
    refute_includes found.("class Late < Shelf::Base\n  include MoneyHelper\nend\n"), "total_line"
  end

  # The interface of a helper asks each view for the methods of helper_method.
  # Where a view takes no argument for one, an interface that takes any is
  # more than the view answers, and the checker refused each helper of each
  # view. Where one view differs from another, the interface stays wide.
  def test_the_interface_of_a_helper_takes_what_the_views_take
    shop = Shop.facts
    read = shop.with(views: shop.views.select { _1.owner == "::ReceiptMailer" })
    taking = Sigfactory::Results::Decision.new(owner: "::ReceiptMailer::HelperMethods", name: "store_name", singleton: false, type: "::String", reason: nil, pure: false, takes: "::ReceiptMailer#store_name")
    asked = lambda do |facts, decisions|
      written = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, [], decisions)
      written.fetch("money_helper.rbs")[/^ *interface ::MoneyHelper::_View\n.*?^ *end/m].to_s[/def store_name: (\(.*?\)) \?/, 1]
    end
    known = Sigfactory::Results::NONE.with(methods: [taking])
    assert_equal "(*untyped, **untyped)", asked.(read, Sigfactory::Results::NONE)
    assert_equal "()", asked.(read, known)
    other = read.views.first.with(owner: "::OrdersController", helpers: read.views.first.helpers - ["ReceiptMailer::HelperMethods"])
    assert_equal "(*untyped, **untyped)", asked.(read.with(views: read.views + [other]), known)
  end

  def write(dir, path, text)
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), text)
  end

  # A library may define a helper as the routes load, as Devise does for each
  # `devise_for`. Rails loads them at the first request, so the check loads
  # them before it reads what a view answers.
  def test_a_helper_calls_what_the_routes_gave_the_views
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/orders_controller.rb"), "class OrdersController < ActionController::Base\n  def show = head(:ok)\nend\n")
      File.write(File.join(dir, "config/routes.rb"), <<~RUBY)
        Rails.application.routes.draw do
          ActionController::Base.class_eval do
            def member_signed_in? = true
            helper_method :member_signed_in?
          end
          resources :orders, only: :show
        end
      RUBY
      File.write(File.join(dir, "app/helpers/members_helper.rb"), <<~RUBY)
        module MembersHelper
          def greeting = member_signed_in? ? "Hello" : ""
          def farewell = member_singed_in? ? "Bye" : ""
        end
      RUBY
      FileUtils.rm(File.join(dir, "app/mailers/receipt_mailer.rb"))
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[3], out.lines.filter_map { _1[/members_helper\.rb:(\d+):/, 1] }, out + err
    end
  end

  # A constant that holds `Rails.application.routes.url_helpers` gives that
  # module its name, and the module answers each helper of the routes, also
  # after Rails draws them again.
  def test_a_constant_with_the_route_helpers_answers_them
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/links.rb"), <<~RUBY)
        class Links
          URLS = Rails.application.routes.url_helpers
          def right = [URLS.order_path(1), URLS.order_url(1, host: "shop.example")]
          def wrong = URLS.ordr_path(1)
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[4], out.lines.filter_map { _1[/links\.rb:(\d+):/, 1] }, out + err
    end
  end
end

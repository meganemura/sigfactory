# frozen_string_literal: true

require "test_helper"

# Which modules of the app stand in no controller, and what that leaves of
# the calls that can run an action without its callbacks.
class AwayModulesTest < Minitest::Test
  PLACE = Sigfactory::Facts::Place.new(path: "app/controllers/orders.rb", line: 3)
  ORDERS = Sigfactory::Facts::Controller.new(
    name: "::Orders", actions: %w[show],
    callbacks: [Sigfactory::Facts::ActionCallback.new(method: "find_order", only: nil, except: [], conditional: false)],
    defined: { "show" => PLACE.with(line: 2), "find_order" => PLACE.with(line: 6), "paging" => PLACE.with(path: "app/controllers/concerns/paging.rb", line: 2) }
  )
  CONTROLLER = "class Orders < Base\n  def show\n    @order.note\n  end\n  private\n  def find_order\n    @order = Order.find_by(id: 1)\n    head :not_found unless @order\n  end\nend\n"
  LISTED = "module Listed\n  extend ActiveSupport::Concern\n  included { scope :a, 1 }\n  class_methods do\n    def list(name) = define_method(:list_name) { send(name) }\n  end\n  def neighbours = public_send(list_name)\nend\n"

  def away(*texts) = Sigfactory::AwayModules.names(texts.map { Prism.parse(_1).value }, [ORDERS])

  def noted?(files, others = {})
    Sigfactory::Guarded.notes({ "app/controllers/orders.rb" => CONTROLLER, **files }, [ORDERS], [["::Orders", "@order", "::Order | nil"]], others:).any? { _1.line == 2 }
  end

  def test_a_module_is_away_where_no_controller_answers_its_methods
    assert_equal Set["Listed"], away(LISTED, "class Order\n  include Listed\nend\n")
    assert_equal Set["Shop::Listed"], away("module Shop\n  module Listed\n    def a = 1\n  end\nend\n")
    assert_empty away("module Paging\n  def paging = send(name)\nend\n")
    assert_empty away("module Listed\n  def self.a = 1\n  class_methods do\n    def b = 1\n  end\nend\n")
  end

  # Code that may put the module on any object while it runs.
  def test_a_module_that_the_code_hands_on_is_not_away
    ["order.extend(Listed)\n", "def go = extend(Listed)\n", "KINDS = [Listed].freeze\n", "Object.const_get(\"Shop::Listed\")\n", "list(:Listed)\n",
     "def go(kind) = extend(kind)\n", "Orders.include(kinds.first)\n", "Orders.send(:include, kind)\n"].each { assert_empty away(LISTED, _1), _1 }
    ["class Order\n  include Listed\nend\n", "Listed::KINDS\n", "module Listed\n  def more = 1\nend\n"].each { refute_empty away(LISTED, _1), _1 }
  end

  def test_a_send_in_a_concern_of_a_model_runs_no_action
    assert noted?({})
    assert noted?({ "app/models/concerns/listed.rb" => LISTED })
    refute noted?({ "app/controllers/concerns/paging.rb" => "module Paging\n  def paging = send(name)\nend\n" })
    refute noted?({ "app/models/concerns/listed.rb" => LISTED, "app/models/kind.rb" => "class Kind\n  def go(one) = one.extend(Listed)\nend\n" })
    refute noted?({ "app/models/concerns/listed.rb" => LISTED }, { "script/run.rb" => "Orders.include(kind)\n" })
    refute noted?({ "app/models/concerns/listed.rb" => LISTED.sub("public_send(list_name)", "on(owner) { send(list_name) }") })
    refute noted?({ "lib/any.rb" => "on(owner) { send(name) }\n" })
    # A file the check leaves out.
    assert noted?({}, { "lib/listed.rb" => LISTED })
    assert noted?({}, { "lib/listed.rb" => "module Shop\n#{LISTED}end\n" })
    refute noted?({}, { "lib/paging.rb" => "module Paging\n  def paging = send(name)\nend\n" })
    refute noted?({}, { "lib/listed.rb" => "#{LISTED}send(ARGV.first)\n" })
    refute noted?({}, { "lib/listed.rb" => LISTED.sub("public_send(list_name)", "on(owner) { send(list_name) }") })
    refute noted?({}, { "lib/listed.rb" => LISTED.sub("  def n", "  class Any < Orders\n    def go = send(name)\n  end\n  def n") })
  end
end

# frozen_string_literal: true
# The call shapes whose result the strong parameters contract settles, read
# from the text, and the type they give a controller's def where the
# switch is on and the contract stands in the booted shop.
require_relative "test_helper"

class CallShapesTest < Minitest::Test
  def test_the_shapes_that_return_parameters_are_found_and_the_others_are_not
    text = <<~'RUBY'
      class Sample
        def chained = params.require(:order).permit(:note, :count)
        def named = params.require("order").permit(:note)
        def expected = params.expect(order: [:note, "count"])
        def splat = params.require(*keys).permit(:note)
        def listed = params.require([:order, :item]).permit(:note)
        def two_keys = params.expect(order: [:note], item: [:sku])
        def nested = params.expect(order: [:note, { tags: [] }])
        def array_of_hashes = params.expect(orders: [[:note]])
        def empty = params.expect(order: [])
        def scalar = params.expect(:id)
        def bare = params.permit(:note)
        def returned
          return params.require(:order).permit(:note) if ready?
          nil
        end
        def last_of_two
          note = 1
          params.require(:order).permit(:note)
        end
        def safe = params&.require(:order)&.permit(:note)
        def merged = params.require(:order).permit(:note).merge(by: 1).reverse_merge(at: 2)
        def merged_only = params.merge(by: 1)
      end
    RUBY
    found = Sigfactory::CallShapes.scan(text).to_h { [_1.line, _1.name] }
    assert_equal({ 2 => "require", 3 => "require", 4 => "expect", 17 => "require", 22 => "require" }, found)
  end

  def test_a_direct_shape_cannot_lend_evidence_to_another_def_on_the_same_line
    shape = "def good = params.require(:order).permit(:note)"
    other = "def other = external_value"
    [false, true].each do |bare|
      assert_empty Sigfactory::CallShapes.scan("#{shape}; #{other}", bare:)
      assert_empty Sigfactory::CallShapes.scan("#{other}; #{shape}", bare:)
      assert_equal [1], Sigfactory::CallShapes.scan("#{shape}\n#{other}", bare:).map(&:line)
    end
  end

  def test_only_a_single_unconditional_binding_reaches_the_bare_exit
    seed = <<~'RUBY'
      def draft
        parcel = params.require(:order).permit(:note, labels: [])
        parcel[:note]&.strip!
        parcel[:labels] = Shelf.where(id: parcel[:labels] || @order.labels.map(&:id))
        parcel
      end
    RUBY
    scan = ->(text) { Sigfactory::CallShapes.scan(text, direct: false, bare: true) }
    assert_empty Sigfactory::CallShapes.scan(seed)
    assert_equal [[1, 2, "require"]], scan.call(seed).map { [_1.line, _1.call, _1.name] }
    assert_empty scan.call("def other = params.require(:order).permit(:note)")
    assert_empty scan.call(seed.sub("parcel =", "parcel ||="))
    assert_empty scan.call(seed.sub("params.require", "other.require"))
    assert_empty scan.call(seed.sub("permit(:note", "permit(parcel = :note"))
    assert_empty scan.call(seed.sub("draft", "draft(parcel)"))
    assert_empty scan.call(seed.sub("def draft", "def other = 1; def draft"))
    assert_empty scan.call(seed.sub("labels: [])", "labels: []) if ready?"))
    assert_empty scan.call(seed.sub("  parcel\n", "  other\n"))
    assert_empty scan.call(seed.sub("end", "rescue; nil; end"))
    [
      "parcel = nil", "parcel, tail = values", "parcel[:note] = (parcel = 1)",
      "parcel = 1 if ready?", "return 1 if ready?", "yield", "loop { parcel = 1 }",
      "binding.local_variable_set(:parcel, 1)", 'eval("parcel = 1")',
      "send(action, :parcel)", "method(:binding).call", "parcel.map { break 1 }"
    ].each do |edit|
      assert_empty scan.call(seed.sub("parcel[:note]&.strip!", edit)), edit
    end
  end

  def test_a_shape_on_a_controllers_route_parameters_gives_parameters
    result = Sigfactory::Results::Result.new(path: "app/controllers/boxes_controller.rb", line: 2, owner: "::BoxesController",
      name: "box_params", singleton: false, body: "untyped", input: nil, body_text: nil, returns: [], built: false)
    found = Sigfactory::CallShapes::Found.new(line: 2, call: 3, name: "require")
    call = ->(type) do
      Sigfactory::Parameters::Call.new(path: result.path, line: 3, name: "require", kind: "send", receiver: "params",
        receiver_type: type, reached: [], arguments: [], keywords: {}, spread: nil)
    end
    workspace = Sigfactory::Workspace.allocate
    shaped = ->(type) { workspace.shaped([result], { [result.path, 2] => found }, [call.(type)]).first.body }
    assert_equal "::ActionController::Parameters", shaped.("::ActionController::Parameters")
    assert_equal "::ActionController::Parameters", shaped.("::Sigfactory::RouteParameters::BoxesController")
    assert_equal "untyped", shaped.("::Sigfactory::RouteParameters::BoxesController | nil")
    assert_equal "untyped", shaped.("::Hash[::Symbol, untyped]")
    assert_equal "untyped", shaped.(nil)
  end

  def test_a_controller_def_ending_in_a_shape_returns_parameters_unless_the_switch_is_off
    bare = ENV.delete("SIGFACTORY_BARE_ENDS")
    old = ENV["SIGFACTORY_CALL_SHAPES"]
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/orders_controller.rb"), <<~'APP')
        class OrdersController < ActionController::Base
          def show
            head :ok
          end

          private

          def order_params
            params.require(:order).permit(:note, :count)
          end

          def draft
            parcel = params.require(:order).permit(:note)
            parcel[:note] = "ready"
            parcel
          end

          def item_params
            params.expect(item: [:sku])
          end

          def both_params
            params.expect(order: [:note], item: [:sku])
          end

          def merged_params
            params.require(:order).permit(:note).merge(count: 1)
          end

          def listed_params
            params.require([:order, :item])
          end
        end
      APP
      arms = ["0", nil, "0"].each_with_index.map do |mode, index|
        ENV["SIGFACTORY_BARE_ENDS"] = index == 2 ? "1" : "0"
        ENV["SIGFACTORY_CALL_SHAPES"] = mode
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        File.read(File.join(dir, "sig/sigfactory/orders_controller.rbs"))
      end
      arms.take(2).each { assert_match(/def draft: .* -> untyped$/, _1) }
      assert_match(/def draft: .* -> ::ActionController::Parameters$/, arms.last)
      assert_match(/def order_params: .* -> untyped$/, arms.last)
      %w[order_params item_params both_params listed_params].each { assert_match(/def #{_1}: .* -> untyped$/, arms.first) }
      %w[order_params item_params merged_params].each { assert_match(/def #{_1}: .* -> ::ActionController::Parameters$/, arms[1]) }
      %w[both_params listed_params].each { assert_match(/def #{_1}: .* -> untyped$/, arms[1]) }
    end
  ensure
    ENV["SIGFACTORY_BARE_ENDS"] = bare
    ENV["SIGFACTORY_CALL_SHAPES"] = old
  end
end

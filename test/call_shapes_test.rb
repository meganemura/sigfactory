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
        def cut = params.require(:order).permit(:note, :by).compact.slice(:note).merge(by: 1).except(:at)
        def picked = params.require(:order).permit(:note).slice(:note) { 1 }
        def fetched = params.fetch(:order, {}).permit(:note)
        def fetched_plain = params.fetch(:order).permit(:note).merge(by: 1)
        def fetched_other = params.fetch(:order, order).permit(:note)
        def fetched_block = params.fetch(:order) { order }.permit(:note)
        def required_two = params.require(:order, {}).permit(:note)
        def summed = params.require(:order).permit(:note).to_h
      end
    RUBY
    found = Sigfactory::CallShapes.scan(text)
    assert_equal({ 2 => "require", 3 => "require", 4 => "expect", 17 => "require", 22 => "require", 24 => "require", 26 => "fetch", 27 => "fetch" }, found.to_h { [_1.line, _1.name] })
    assert_equal({ 22 => %w[merge reverse_merge], 24 => %w[compact slice merge except], 27 => %w[merge] }, found.to_h { [_1.line, _1.through] }.reject { _2.empty? })
  end

  def test_a_line_that_starts_two_defs_names_neither
    shape = "def draft = params.require(:order).permit(:note)"
    assert_equal [1], Sigfactory::CallShapes.scan(shape).map(&:line)
    assert_empty Sigfactory::CallShapes.scan("def raw(value) = value; #{shape}")
  end

  def test_a_shape_on_a_controllers_route_parameters_gives_parameters
    result = Sigfactory::Results::Result.new(path: "app/controllers/boxes_controller.rb", line: 2, owner: "::BoxesController",
      name: "box_params", singleton: false, body: "untyped", input: nil, body_text: nil, returns: [], built: false)
    found = Sigfactory::CallShapes::Found.new(line: 2, call: 3, name: "require", through: [])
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

  def test_a_controller_def_ending_in_a_shape_returns_parameters
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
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

          def cut_params
            params.require(:order).permit(:note).compact.merge(count: 1)
          end

          def fetched_params
            params.fetch(:order, {}).permit(:note)
          end

          def listed_params
            params.require([:order, :item])
          end
        end
      APP
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      written = File.read(File.join(dir, "sig/sigfactory/orders_controller.rbs"))
      %w[order_params item_params merged_params cut_params fetched_params].each { assert_match(/def #{_1}: .* -> ::ActionController::Parameters$/, written) }
      %w[draft both_params listed_params].each { assert_match(/def #{_1}: .* -> untyped$/, written) }
    end
  end
end

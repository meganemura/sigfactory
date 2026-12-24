# frozen_string_literal: true
# The calls that give Parameters whatever the request holds, found in a
# text, and the types they give a controller where the contract on permit
# stands in the booted shop.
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
        def held
          kept = params.require(:order).permit(:note)
          keep(params.fetch(:order, {}).permit(:note)) { params.require(:order).permit(:by) }
        end
      end
    RUBY
    lines = text.lines
    names = Sigfactory::CallShapes.of(text).map { |call| [lines[call.location.start_line - 1][/def (\w+)/, 1] || "in a body", call.name] }.sort
    assert_equal [["chained", :require], ["cut", :require], ["expected", :expect], ["fetched", :fetch], ["fetched_plain", :fetch], ["in a body", :fetch],
      ["in a body", :require], ["in a body", :require], ["in a body", :require], ["in a body", :require], ["merged", :require], ["named", :require], ["picked", :require], ["summed", :require]], names

    # The text of the rounds keeps every line and column, and a quote of it
    # turns back into the app's.
    written = Sigfactory::CallShapes.written(text)
    assert_equal lines.map(&:length), written.lines.map(&:length)
    assert_includes written, "def chained = params.requir_(:order).permit(:note, :count)"
    assert_includes written, "def fetched = params.fetc_(:order, {}).permit(:note)"
    assert_includes written, "def expected = params.expec_(order: [:note, \"count\"])"
    assert_includes written, "def two_keys = params.expect(order: [:note], item: [:sku])"
    assert_equal text, Sigfactory::CallShapes.unwritten(written)
  end

  def test_a_shape_gives_parameters_wherever_a_controller_writes_it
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

          def chosen_params
            if params[:full]
              params.require(:order).permit(:note, :count)
            else
              params.require(:order).permit(:note)
            end
          end
          
          def noted(params) = params.key?(:note)
          
          def handed_params = noted(params.fetch(:order, {}).permit(:note))
          
          def required_params = params.require(:order)
          
          def listed_params
            params.require([:order, :item])
          end
        end
      APP
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      written = File.read(File.join(dir, "sig/sigfactory/orders_controller.rbs"))
      %w[order_params draft item_params merged_params cut_params fetched_params chosen_params].each { assert_match(/def #{_1}: .* -> ::ActionController::Parameters$/, written) }
      %w[both_params required_params listed_params].each { assert_match(/def #{_1}: .* -> untyped$/, written) }
      assert_match(/def noted: \(::ActionController::Parameters params\) .* -> bool$/, written)
    end
  end
end

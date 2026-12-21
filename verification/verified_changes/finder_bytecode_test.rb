# frozen_string_literal: true

require "minitest/autorun"
require_relative "finder_bytecode"

class ByteNotesController < ActionController::Base
  before_action :load_note, only: :show

  private

  def load_note
    @note = Note.find(params[:id])
  end
end

class FinderBytecodeTest < Minitest::Test
  Rules = VerifiedChanges::FinderBytecode

  def parse(statement)
    Prism.parse("def load_note; #{statement}; end").value.statements.body.first
  end

  def test_loaded_body
    routes = ActionDispatch::Routing::RouteSet.new
    routes.draw { resources :byte_notes }
    controller = ByteNotesController
    original = controller.instance_method(:load_note)
    source = parse("@note = Note.find(params[:id])")
    evidence = Rules.capture(controller, routes.routes, source)
    assert_equal [:renewed], Rules.check_samples([evidence])
    loaded = Rules.decode(RubyVM::InstructionSequence.of(original).to_a)
    mismatches = ["@note = Note.find(params[:other])", "@other = Note.find(params[:id])",
                  "@note = Other.find(params[:id])"].map do |statement|
      node = parse(statement)
      assert_nil Rules.capture(controller, routes.routes, node)
      [Rules.source(node), loaded]
    end
    Rules.certify(mismatches)
    controller.class_eval do
      def load_note
        @note = Note.find(params[:other])
      end
    end
    assert_nil Rules.capture(controller, routes.routes, source)
    controller.class_eval do
      def load_note
        @note = Note.find(params[:id])
        @note = nil
      end
    end
    assert_nil Rules.capture(controller, routes.routes, source)
  ensure
    controller.define_method(:load_note, original)
    controller.send(:private, :load_note)
  end
end

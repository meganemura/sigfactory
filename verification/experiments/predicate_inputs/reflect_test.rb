# frozen_string_literal: true

require_relative "predicate_cases"
require_relative "../../../lib/sigfactory/reflect"

class ReflectPredicateTest < Minitest::Test
  include PredicateCases

  def test_comparison_inputs
    reflect = Sigfactory::Reflect
    templates = reflect.const_get(:PlainTemplates)
    each_input do |expected, match, converter|
      symbol = Ripper.sexp(match ? ":send" : ":other")[1][0][1]
      symbol[1][0] = converter if expected.nil?
      observe(templates.singleton_class, :handed_send?, expected) do
        templates.send(:lookup_moved?, symbol, [])
      end

      command = Ripper.sexp(match ? "send 1" : "other 1")
      command[1][0][1][0] = converter if expected.nil?
      observe(templates.singleton_class, :send_name?, expected) do
        templates.send(:lookup_moved?, command, [])
      end

      call = Ripper.sexp(match ? "turbo_stream.replace 1" : "turbo_stream.other 1")[1][0]
      call[1][1][0] = converter if expected.nil?
      observe(reflect.singleton_class, :stream_action?, expected) { reflect.send(:stream_call?, call) }
    end
  end
end

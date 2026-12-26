# frozen_string_literal: true

require_relative "test_helper"

# The types that the bodies of the booted app's gems give, in the signatures
# of an app that asks for types from the code.
class ReadingShopTest < Minitest::Test
  APP = <<~RUBY
    class Slip
      def initialize = @flash = ActionDispatch::Flash::FlashHash.new
      def stamp = @flash.delete("a")
      def shown = stamp
    end
  RUBY

  def test_a_method_that_ends_in_a_call_of_a_gem
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      File.write(File.join(dir, "app/models/slip.rb"), APP)
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      written = File.read(File.join(dir, "sig/sigfactory/slip.rbs"))
      assert_match(/def stamp: .* -> ::ActionDispatch::Flash::FlashHash$/, written)
      results = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::RESULTS)))
      typed = results.fetch("library").map { "#{_1["owner"]}##{_1["name"]} #{_1["type"]}" }
      assert_includes typed, "::ActionDispatch::Flash::FlashHash#delete ::ActionDispatch::Flash::FlashHash"

      # What those types take for granted has a name, and an app that says it
      # does not hold gets none of them.
      premise = Sigfactory::Reading::Premises::SENTENCES.fetch(:single_objects)
      status, out, err = Shop.sigfactory(dir, "assumed", "--json")
      assert_equal 0, status, err
      rows = out.lines.map { JSON.parse(_1) }.select { _1.key?("types") }
      assert_equal Sigfactory::Reading::Premises::SENTENCES.values, rows.map { _1.fetch("assumed") }
      assert_includes rows.first.fetch("types"), "::ActionDispatch::Flash::FlashHash#delete"
      assert_match(/\A\d+ types read from the bodies of methods, which \d+ calls get\z/, rows.first.fetch("method"))
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "Sigfactory.does_not_hold #{premise.inspect}\n", mode: "a")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      assert_match(/def stamp: .* -> untyped$/, File.read(File.join(dir, "sig/sigfactory/slip.rbs")))
    end
  end
end

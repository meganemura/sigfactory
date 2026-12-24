# frozen_string_literal: true

require_relative "test_helper"

# The types that the bodies of the booted app's gems give, in the signatures
# of an app: only where SIGFACTORY_READ_BODIES=1 asks for them.
class ReadingShopTest < Minitest::Test
  APP = <<~RUBY
    class Slip
      def initialize = @flash = ActionDispatch::Flash::FlashHash.new
      def stamp = @flash.delete("a")
      def shown = stamp
    end
  RUBY

  def test_a_method_that_ends_in_a_call_of_a_gem
    before = ENV["SIGFACTORY_READ_BODIES"]
    ENV["SIGFACTORY_READ_BODIES"] = "1"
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
      ENV.delete("SIGFACTORY_READ_BODIES")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      assert_match(/def stamp: .* -> untyped$/, File.read(File.join(dir, "sig/sigfactory/slip.rbs")))
    end
  ensure
    ENV["SIGFACTORY_READ_BODIES"] = before
  end
end

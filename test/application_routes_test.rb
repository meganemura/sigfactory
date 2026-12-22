# frozen_string_literal: true

require "test_helper"

class ApplicationRoutesTest < Minitest::Test
  def test_routes_are_specific_to_the_booted_receiver
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "sig/sigfactory")
      probe = "app/models/route_probe.rb"
      Probe.write(dir, probe, "class RouteProbe\n  def helpers = Rails.application.routes.url_helpers\nend\n")
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      read = lambda do
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        File.readlines(File.join(path, "rails.rbs"), chomp: true).grep(/^  def self.application:/)
      end
      assert_equal ["  def self.application: () -> ::Sigfactory::ApplicationObject"], read.call
      assert_includes File.read(File.join(path, "_application_object.rbs")), "def routes: () ?{ (untyped) -> untyped } -> ::ActionDispatch::Routing::RouteSet"
      assert_includes File.read(File.join(path, "rails/engine.rbs")), "def routes: () ?{ (untyped) -> untyped } -> untyped"
      refute_match(/def routes:/, File.read(File.join(path, "shop/application.rbs")))
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", probe)
      assert_equal 0, status, out + err
      Probe.write(dir, "app/models/route_write.rb", <<~SRC)
        class RouteWrite
          def change = Rails.application.instance_variable_set(:@routes, 7)
        end
      SRC
      assert_equal ["  def self.application: () -> ::Shop::Application"], read.call
      refute File.exist?(File.join(path, "_application_object.rbs"))
    end
  end
end

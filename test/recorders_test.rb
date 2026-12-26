# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# Rails keeps no record of an enum's options, a scope's body, or the target
# of delegate_missing_to. They are recorded as the app makes them, so an app
# that loads its models while it boots has the facts of one that does not.
class RecordersTest < Minitest::Test
  # `settled` and `open` call scopes that the enum makes. A class method of
  # the app's own answers ahead of the enum's scope of its name, so what
  # `sent` gives is not known.
  SCOPES = <<~RUBY
    scope :settled, -> { paid.order(:id) }
      scope :open, -> { not_shipped }
      scope :sent, -> { shipped }
      def self.shipped = [7]
  RUBY

  # Starts the process again with the script and its arguments alone, as
  # Bundler does where the lock names another version of it. Bundler runs
  # the script by its first line. A Ruby that the app starts beside itself
  # may hold another ActiveRecord::Base, where nothing is to record.
  AGAIN = <<~RUBY
    #!/usr/bin/env ruby
    exec({ "STARTED" => "1" }, RbConfig.ruby, __FILE__, *ARGV) unless ENV["STARTED"]
    abort "no child" unless system(RbConfig.ruby, "-e", "module ActiveRecord; class Base; end; end")
    APP_PATH = File.expand_path("../config/application", __dir__)
    require_relative "../config/boot"
    require "rails/commands"
  RUBY

  # A library that keeps Rails' def under another name and calls it from
  # its own. A module put in front of both would be called without end.
  ALIASED = <<~RUBY
    ActiveSupport.on_load(:active_record) do
      class << self
        alias_method :scope_as_rails_has_it, :scope
        def scope(name, body, &block) = scope_as_rails_has_it(name, body, &block)
      end
    end
  RUBY

  def test_an_app_that_loads_eagerly_has_the_same_models
    Shop.require!(self)
    eager_load = { "config/initializers/eager.rb" => "Rails.application.config.eager_load = true\n" }
    lazy, eager, aliased = [{}, eager_load.merge("bin/rails" => AGAIN), eager_load.merge("config/initializers/aliased.rb" => ALIASED)].map { models(_1) }

    order = lazy.find { _1.fetch("name") == "Order" }
    refute_empty order.fetch("enums")
    reasons = order.fetch("untyped").select { _1.fetch("subject").start_with?("scope ") }.to_h { [_1.fetch("subject"), _1.fetch("reason")] }
    assert_equal ["scope sent"], reasons.keys & ["scope settled", "scope open", "scope sent"]
    assert_match(/its body calls shipped, which is not shown to be a scope/, reasons.fetch("scope sent"))
    assert_equal lazy.map { _1.fetch("name") }, eager.map { _1.fetch("name") }
    lazy.zip(eager) { |one, other| one.each { |key, value| assert_equal value, other.fetch(key), "#{one.fetch("name")} #{key}" } }

    # The other name of Rails' def is one more class method of each model.
    kept = aliased.find { _1.fetch("name") == "Order" }
    assert_equal order.fetch("enums"), kept.fetch("enums")
    assert_equal order.fetch("untyped"), kept.fetch("untyped").reject { _1.fetch("subject") == "scope scope_as_rails_has_it" }
  end

  def models(files)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "app/models/order.rb")
      File.write(path, File.read(path).sub(/^  enum :status, .*\n/) { "#{_1}  #{SCOPES}" })
      files.each { |name, text| File.write(File.join(dir, name), text) }
      status, out, err = Shop.sigfactory(dir, "facts", "--json")
      assert_equal [0, ""], [status, err]
      JSON.parse(out).fetch("models")
    end
  end
end

# frozen_string_literal: true

require "test_helper"
require "open3"

class ArgumentRuntime < Minitest::Test
  def test_find_results
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      out, err, status = Bundler.with_unbundled_env do
        Open3.capture3(RbConfig.ruby, "-e", <<~'SRC', chdir: dir)
          require_relative "config/environment"
          Rails.application.eager_load!
          customer = Customer.create!(name: "Fixture")
          id = Order.create!(customer: customer).id
          [id, [id]].each do |ids|
            wanted = Order.find(ids)
            checks = [
              -> { wanted.each { |one| one.nmae if one.respond_to?(:nmae) } },
              -> { wanted.each { |one| next unless defined?(one.nmae); one.nmae } },
              -> { wanted.each { |one| defined?(one.nmae) && one.nmae } },
              -> { wanted.map(&42) },
              -> { wanted.each(&"x") },
              -> { wanted.each_with_index(&true) },
              -> { wanted.fetch("bad") { 3 } },
              -> { wanted.each { |one| defined?(one.nmae) } },
              -> { wanted.each { |one| one.nmae if defined?(one.nmae) } },
              -> { wanted.each { |one| one.nmae } }
            ]
            outcomes = checks.map do |call|
              call.call.class
            rescue TypeError, NoMethodError => e
              e.class
            end
            puts [wanted.class.name, *outcomes.map(&:name)].join(", ")
          end
        SRC
      end
      assert status.success?, err
      assert_equal ["Order, NoMethodError, NoMethodError, NoMethodError, TypeError, TypeError, TypeError, NoMethodError, NoMethodError, NoMethodError, NoMethodError",
                    "Array, Array, Array, Array, TypeError, TypeError, TypeError, TypeError, Array, Array, NoMethodError"], out.lines.last(2).map(&:strip)
    end
  end
end

# frozen_string_literal: true

# With grape 2.3.0 and grape-entity 1.0.1 installed alongside Shop dependencies,
# run bundle exec ruby -Itest PATH from the checkout under test.
require "test_helper"
require "open3"
class EntityRead < Minitest::Test
  def test_alias
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, Sigfactory::Init::CONFIG), "a") { |f| f.puts "\nSigfactory.grape_check_entities = true" }
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root, "Gemfile"), "a") { |f| f.puts "\ngem 'grape', '2.3.0'\ngem 'grape-entity', '1.0.1'" }
      path = "app/models/public_api.rb"
      source = <<~'SRC'
        class PublicApi < Grape::API
          format :json
          class OrderEntity < Grape::Entity
            expose :bonus_count
          end
          class TypoEntity < Grape::Entity
            expose :bonus_typo
          end
          get :show do
            name = "bonus_count"
            order = Order.select("orders.*, 3 #{name}").first!
            present order, with: OrderEntity
          end
          def self.control = 7.missing_control
          get :bad do
            present Order.first!, with: TypoEntity
          end
        end
      SRC
      source = source.sub('3 #{name}', "3 bonus_count") if ENV["LITERAL"] == "1"
      source = source.sub('3 #{name}', '3 AS #{name}') if ENV["EXPLICIT"] == "1"
      Probe.write(root, path, source)
      script = <<~SRC
        require_relative "config/environment"
        Rails.application.eager_load!
        Customer.connection.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        Order.connection.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        res = Rack::MockRequest.new(PublicApi).get("/show")
        p [res.status, JSON.parse(res.body)]
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [200, {"bonus_count" => 3}].inspect, out.lines.last.strip
      status, report, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report.lines.grep(/public_api/)
      assert_equal 1, status, err
      assert_includes report, "missing_control"
      assert_includes report, "bonus_typo" if ENV["LITERAL"] == "1"
      refute_includes report, "bonus_count"
    end
  end
end

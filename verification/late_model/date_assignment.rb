# Observations before persistence, on the Shop bundle. No claim about other adapters.
require "test_helper"
class DatePaths < Minitest::Test
  def test_paths
    Dir.mktmpdir do |dir|
      Shop.copy(dir,database: true)
      script = <<~'SRC'
        require "./config/environment"
        Rails.application.eager_load!
        puts ActiveRecord.version
        [[Coupon,:expires_on],[Order,:placed_at]].each do |klass,key|
          [3, true, "2024-02-02", nil, Date.today].each do |v|
            paths = {
              constructor: -> { klass.new(key => v) },
              writer: -> { klass.new.tap { |obj| obj.public_send("#{key}=", v) } },
              assign: -> { klass.new.tap { |obj| obj.assign_attributes(key => v) } },
              bracket: -> { klass.new.tap { |obj| obj[key] = v } },
              write: -> { klass.new.tap { |obj| obj.write_attribute(key,v) } },
              scope: -> { klass.where(key => v).new },
              defaults: -> { klass.create_with(key => v).new }
            }
            p [key,v.class,paths.transform_values { |f| begin; f.call.public_send(key).class.name; rescue StandardError => e; e.class.name; end }]
          end
        end
      SRC
      out,err,ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:dir) }
      assert ok.success?,err
      puts out
    end
  end
end

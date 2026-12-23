# Run from the repo root with the locked grape group installed. ENTITIES=0 checks defaults.
# PAIR=1 checks successful calls on the same line with distinct presenters.
require "test_helper"

class GrapeBoot < Minitest::Test
  def test_present_columns
    pair = ENV["PAIR"] == "1"
    enabled = ENV.fetch("ENTITIES", "1") == "1"
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.grape_check_entities = true" } if enabled
      File.open(File.join(root,"Gemfile"),"a") { _1.puts "\ngem 'grape', '4.1.0'\ngem 'grape-entity','1.1.0'" }
      path = "app/api/orders_api.rb"
      Probe.write(root,"app/entities/order_entity.rb","class OrderEntity < Grape::Entity\n  expose :nmae\nend\n")
      if pair
        Probe.write(root, "app/entities/valid_view.rb", <<~SRC)
          class ValidView
            def self.represent(object, **options) = {ok: object.is_a?(Order)}
          end
        SRC
      end
      call = pair ? "present :one, nil, with: OrderEntity; present Order.new, with: ValidView" : "present Order.new, with: OrderEntity"
      length = pair ? 19 : 1
      Probe.write(root,path,<<~SRC)
        class OrdersApi < Grape::API
          format :json
          get :ascii do
            "#{'a' * length}"; #{call}
          end
          get :utf do
            "#{'あ' * length}"; #{call}
          end
        end
      SRC
      Bundler.with_unbundled_env do
        ENV.delete("BUNDLE_FROZEN")
        assert system("bundle","lock","--local",chdir: root)
        lock = File.join(root, "Gemfile.lock")
        sums = File.readlines("Gemfile.lock").grep(/ sha256=/).to_h { |l| [l.split(" sha256=").first, l] }
        File.write(lock, File.read(lock).sub(/CHECKSUMS.*?BUNDLED WITH/m) { |part| part.lines.map { |line| sums.fetch(line.chomp, line) }.join })
        assert system("bundle","exec","ruby","-e",<<~SRC,chdir:root)
          require "./config/environment"
          require "rack/mock"
          %w[ascii utf].each do |name|
            begin
              response = Rack::MockRequest.new(OrdersApi).get("/"+name)
              if ENV["PAIR"] == "1"
                abort response.body unless response.status == 200 && JSON.parse(response.body)["ok"] == true
                next
              end
              abort "expected missing attribute"
            rescue NoMethodError => e
              raise if ENV["PAIR"] == "1"
              raise unless e.message.include?("nmae")
            end
          end
        SRC
      end

      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      text = File.read(File.join(root, "sig/sigfactory/_endpoints.rbs"))
      assert_equal enabled, text.include?("def nmae:")
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      assert_equal(enabled && !pair ? 1 : 0, code, msg + err)
      assert_equal(enabled && !pair ? [4, 7] : [], msg.scan(%r{orders_api[.]rb:([0-9]+):.*nmae}).flatten.map(&:to_i))
    end
  end
end

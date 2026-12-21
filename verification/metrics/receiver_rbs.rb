# frozen_string_literal: true

# Run with bundle exec ruby verification/metrics/receiver_rbs.rb.
# A negative control passes the result to an Integer sink to expose String.
require "open3"
require "tmpdir"

module ReceiverRBS
  module_function

  def signatures(app_first, routes_first)
    app = ["App", "_BootApp"]
    routes = ["Routes", "_BootRoutes"]
    app.reverse! unless app_first
    routes.reverse! unless routes_first
    <<~RBS
      class App
        def routes: () -> Routes
      end
      class Routes
        def url_helpers: (?bool) -> Module
      end
      interface _BootApp
        def routes: () -> (#{routes.join(" & ")}) | () ?{ (?) -> untyped } -> untyped
      end
      interface _BootRoutes
        def url_helpers: () -> singleton(Helpers) | (?untyped) ?{ (?) -> untyped } -> untyped
      end
      module Helpers
        def self.article_path: (*untyped, **untyped) -> String
      end
      class Foo
        def consume: (Integer) -> void
        def check: () -> void
        def app: () -> (#{app.join(" & ")})
      end
    RBS
  end

  SAMPLE = <<~RUBY_SAMPLE
    class Foo
      def check
        routes = app.routes
        consume(routes.url_helpers.article_path)
        consume(routes.class.new.url_helpers.article_path)
        consume(routes.clone.url_helpers.article_path)
        consume(app.class.new.routes.url_helpers.article_path)
        consume(app.routes.dup.url_helpers.article_path)
        consume(app.routes.url_helpers.article_path)
        consume(app.routes.class.new.url_helpers.article_path)
        consume(app.routes.url_helpers(false).article_path)
        consume(app.routes.url_helpers {}.article_path)
        consume(app.routes {}.url_helpers.article_path)
      end
    end
  RUBY_SAMPLE

  def check
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/sig")
      File.write("#{dir}/Steepfile", "target :app do\n signature 'sig'\n check 'sample.rb'\nend\n")
      File.write("#{dir}/sample.rb", SAMPLE)
      [true, false].repeated_permutation(2) do |a, r|
        File.write("#{dir}/sig/test.rbs", signatures(a, r))
        out, status = Open3.capture2e("bundle", "exec", "steep", "check", "-j1", chdir: dir)
        errors = out.scan(/^sample\.rb:(\d+):\d+: \[error\] (.+)$/)
        raise out unless status.exitstatus == 1 && errors.length == out.scan(/\[error\]/).size
        typed = errors.filter_map { |line, msg| line.to_i if msg.include?("type `::String`") }
        missing = errors.filter_map { |line, msg| line.to_i if msg.include?("does not have method `article_path`") }
        expected = a && r ? [4, 9] : []
        absent = a && r ? [5, 6, 7, 8, 10] : (4..(a ? 12 : 13)).to_a
        unless typed.sort == expected && missing.sort == absent && errors.size == expected.size + absent.size
          raise out
        end
        puts "nominal first app=#{a} routes=#{r} String=#{typed.size} missing=#{missing.size}"
      end
    end
  end
end

ReceiverRBS.check if $PROGRAM_NAME == __FILE__

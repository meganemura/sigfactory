# frozen_string_literal: true

# Runs the spec or the test of each form in a copy of the Shop and prints what `given_of` was given.
# ruby quiet_spec_truth.rb SHOP GEMS [form...]   GEMS: a folder that holds rspec-rails and what it needs.
require "tmpdir"
require "fileutils"
require "open3"
ENV.delete("ONLY")
load File.join(__dir__, "quiet_spec_shop_cases.rb")
shop, gems, *names = ARGV
RUN = <<~'RUBY'
  $LOAD_PATH.concat(Dir[File.join(ENV.fetch("GEMS"), "{rspec,diff-lcs}*", "lib")])
  require "./config/environment"
  if Dir["spec/**/*_spec.rb"].any?
    require "rspec/rails"
    Dir["./spec/support/*.rb"].each { require _1 }
    RSpec::Core::Runner.run(Dir["spec/helpers/given_helper_spec.rb"], $stderr, $stderr)
  else
    require "rails/test_help"
    Minitest.after_run { puts "VALUE #{$given.inspect}" }
    require "./test/helpers/given_helper_test"
    next_run = true
  end
  puts "VALUE #{$given.inspect}" unless next_run
RUBY
(names.empty? ? FORMS.keys : names).each do |name|
  Dir.mktmpdir do |dir|
    copy = File.join(dir, "shop")
    FileUtils.cp_r(shop, copy)
    FileUtils.rm_rf([File.join(copy, "spec"), File.join(copy, "test")])
    FORMS.fetch(name)[0].each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(copy, path)))
      File.write(File.join(copy, path), text)
    end
    File.write(File.join(copy, "run_given.rb"), RUN)
    out, = Open3.capture2e({ "BUNDLE_GEMFILE" => File.join(copy, "Gemfile"), "GEMS" => gems }, "bundle", "exec", "ruby", "run_given.rb", chdir: copy)
    puts out if ENV["LOUD"]
    puts "#{name}: #{out[/^VALUE .*/] || out.lines.last(4).join(" | ")}  #{out[/\d+ (?:examples?|runs), .*/]}"
  end
end

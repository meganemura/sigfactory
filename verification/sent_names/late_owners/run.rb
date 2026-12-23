# frozen_string_literal: true

# A test file, which no boot runs, gives `request` another body on a class of
# Action Controller that it opens under another name. The type that
# `ActionController::Metal#request` has afterwards is wrong for every
# controller. Prints which texts leave the type in place.
#
#   SIGFACTORY=<checkout> ruby run.rb APP    # APP: a booted copy of the shop with a CardsController
require "fileutils"
require "tmpdir"

body = "  def request = :odd\nend\n"
TEXTS = {
  "control: the class itself" => "class ActionController::Base\n#{body}",
  "control: class_eval of the other name" => "Top = ActionController::Base\nTop.class_eval { def request = :odd }\n",
  "another name" => "Top = ActionController::Base\nclass Top\n#{body}",
  "another name in a module" => "module Out\n  Top = ActionController::Metal\nend\nclass Out::Top\n#{body}",
  "by a condition" => "Top = ENV[\"NONE\"] ? CardsController : ActionController::Base\nclass Top\n#{body}",
  "another name of its module" => "AC = ActionController\nclass AC::Base\n#{body}",
  "another name of its module, in a body" => "AC = ActionController\nmodule AC\n  class Base\n    def request = :odd\n  end\nend\n",
  "const_set" => "Object.const_set(:Top, ActionController::Base)\nclass Top\n#{body}",
  "||=" => "Top ||= ActionController::Base\nclass Top\n#{body}",
  "with another" => "Top, REST = ActionController::Base, 1\nclass Top\n#{body}"
}.freeze
tool = File.expand_path(ENV.fetch("SIGFACTORY"))
TEXTS.each do |name, text|
  Dir.mktmpdir do |folder|
    FileUtils.cp_r("#{File.expand_path(ARGV.fetch(0))}/.", folder)
    FileUtils.mkdir_p("#{folder}/test/lib")
    File.write("#{folder}/test/lib/late_test.rb", text)
    done = system({ "BUNDLE_GEMFILE" => "#{tool}/Gemfile" }, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", "rbs", chdir: folder, out: File::NULL, err: File::NULL)
    abort "sigfactory rbs failed" unless done

    kept = File.read("#{folder}/sig/sigfactory/action_controller/metal.rbs").match?(/def request: \(\) -> ::ActionDispatch::Request/)
    puts "#{kept ? "WRONG  " : "untyped"} #{name}"
  end
end

# frozen_string_literal: true

# Asks `sigfactory check` and `sigfactory assumed` of small plain projects
# whose signatures were written by hand. Each form is a class or two with
# their lines, and says whether a line leaves out a nil that the code gives.
#
#   ONLY=a,b CHECKER=steep bundle exec ruby -W0 run.rb CHECKOUT [CHECKOUT...]

require "json"
require "open3"
require "tmpdir"
require "fileutils"

FORMS = {} # name => [says a nil, ruby, rbs, steepfile lines]
def form(name, nils, ruby, rbs, steepfile = "") = FORMS[name.to_s] = [nils, ruby, rbs, steepfile]

load File.join(__dir__, "forms.rb")

GEMSPEC = <<~RUBY
  Gem::Specification.new do |spec|
    spec.name = "desk"
    spec.version = "0.1.0"
    spec.summary = "An invented gem"
    spec.authors = ["Nobody"]
    spec.files = Dir["lib/**/*.rb"]
  end
RUBY

def run(checkout, dir, *args)
  env = { "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }
  Open3.capture3(env, "bundle", "exec", "ruby", "-W0", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", *args, chdir: dir)
end

only = ENV["ONLY"]&.split(",")
jobs = Queue.new
FORMS.each { |name, form| jobs << [name, form] if only.nil? || only.include?(name) }
lock = Mutex.new
Array.new(3) do
  Thread.new do
    while (name, (nils, ruby, rbs, steepfile) = (jobs.pop(true) rescue nil)) && name
      lines = ARGV.flat_map do |checkout|
        Dir.mktmpdir do |dir|
          { "desk.gemspec" => GEMSPEC, "lib/desk.rb" => ruby, "sig/hand/desk.rbs" => rbs,
            "Steepfile" => "target :lib do\n  check \"lib\"\n  signature \"sig\"\n#{steepfile}end\n" }.each do |path, text|
            FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
            File.write(File.join(dir, path), text)
          end
          (ENV["COMMANDS"] || "check --json").split(";").flat_map do |command|
            out, err, status = run(checkout, dir, *command.split)
            rows = out.lines.map { JSON.parse(_1) rescue { "message" => _1.chomp } }
            rows = rows.map { "    #{_1["path"]}:#{_1["line"]}:#{_1["column"]} #{_1["id"]} #{_1["message"].to_s[0, 230]}" }
            ["  #{File.basename(checkout)} #{command} (#{status.exitstatus})", *rows, *(ENV["ERR"] || status.exitstatus.to_i > 1 ? err.lines.last(6).map { "    ! #{_1.chomp}" } : [])]
          end
        end
      end
      lock.synchronize { puts "#{name} (#{nils ? "a nil" : "right"})", lines }
    end
  end
end.each(&:join)

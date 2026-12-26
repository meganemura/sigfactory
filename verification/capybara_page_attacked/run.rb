# frozen_string_literal: true

require "fileutils"; require "tmpdir"; require "open3"
# The folder of a copy of the shop with capybara 3.40.0 in its Gemfile, a config.ru, a test database, and types from bodies on.
BASE = ENV.fetch("BASE")
WT = ENV.fetch("WT"); load File.expand_path(ARGV[0]); pat = Regexp.new(ARGV[1] || "."); chk = (ENV["CHECKERS"] || "scarp,steep").split(",")
q = Queue.new; FORMS.each { |n, f| q << [n, f] if n.match?(pat) && !(ENV["DONE"] && File.exist?(ENV["DONE"]) && File.read(ENV["DONE"]).include?("     #{n.ljust(38)} ")) }; out = Queue.new
Array.new(Integer(ENV["J"] || 3)) { Thread.new { while (n, f = (q.pop(true) rescue nil))
  d = Dir.mktmpdir("cap"); FileUtils.cp_r("#{BASE}/.", d); f = f.dup
  a, b, c = CAP; t = File.read("#{d}/#{a}"); File.write("#{d}/#{a}", t.sub(b, b + c))
  File.write("#{d}/config/sigfactory.rb", File.read("#{d}/config/sigfactory.rb") + "Sigfactory.check_tests = true\n")
  h = f.delete(:helper); File.write("#{d}/test/test_helper.rb", File.read("#{d}/test/test_helper.rb") + h) if h
  f.each { |p, x| FileUtils.mkdir_p(File.dirname("#{d}/#{p}")); File.write("#{d}/#{p}", x) }
  seen = "#{d}/tmp_seen"; file = f.keys.find { _1.match?(/show_(test|spec)/) }
  cmd = file.start_with?("test") ? %w[bundle exec ruby -Itest] + [file] : %w[bundle exec rspec] + [file]
  o, = Open3.capture2e({ "RAILS_ENV" => "test", "SEEN" => seen }, *cmd, chdir: d)
  value = File.exist?(seen) ? File.read(seen) : "?? " + o.lines.grep(/Error|rror:/).first(2).join(" ").strip[0, 200]
  res = chk.map do |k|
    e = { "BUNDLE_GEMFILE" => "#{WT}/Gemfile", "BUNDLE_PATH" => "#{ENV.fetch("SF_BUNDLE")}", "BUNDLE_WITHOUT" => "mutants", "SIGFACTORY_CHECKER" => k }
    o, s = Open3.capture2e(e, "bundle", "exec", "ruby", "-W0", "-I#{WT}/lib", "#{WT}/exe/sigfactory", "rbs", chdir: d)
    File.write("#{Dir.tmpdir}/cap-#{n.gsub(/\W+/, "_")}-#{k}.log", o)
    r = Dir["#{d}/sig/sigfactory/**/*.rbs"].flat_map { File.readlines(_1) }.grep(/def shown:/).map(&:strip).uniq
    u, = Open3.capture2e(e, "bundle", "exec", "ruby", "-W0", "-I#{WT}/lib", "#{WT}/exe/sigfactory", "untyped", chdir: d) if ENV["WHY"]
    File.write("#{Dir.tmpdir}/cap-#{n.gsub(/\W+/, "_")}-#{k}.why", u) if u
    "#{k}#{s.success? ? "" : "!"}: #{r.join(" | ")}"
  end
  bad = res.any? { _1.include?("Session") } && value != "Capybara::Session"
  out << 1; $stdout.write("#{bad ? "HOLE      " : "     "}#{n.ljust(38)} ruby=#{value} #{res.join("  ")}\n"); $stdout.flush
  FileUtils.rm_r(d) unless ENV["KEEP"]
end } }.each(&:join)

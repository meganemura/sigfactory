# Prints every row that each form gives, to compare two checkouts:
# bundle exec ruby rows.rb CHECKOUT FORMS.rb OUT, run from the checkout.
require "json"; require "tmpdir"
dir, forms, out = ARGV
$LOAD_PATH.unshift "#{dir}/test"; require "minitest"; Minitest.singleton_class.define_method(:autorun) {}
require "#{dir}/test/test_helper"
load forms
File.open(out, "w") do |f|
  FORMS.each do |name, code, sig, subject, wrong|
    Dir.mktmpdir do |d|
      files = (code.is_a?(Hash) ? code : {"lib/desk.rb"=>code}).merge("desk.gemspec"=>'Gem::Specification.new { |s| s.name = "desk"; s.version = "1.0"; s.summary = "Desk"; s.authors = ["N"]; s.files = ["lib/desk.rb"] }', "sig/hand/desk.rbs"=>sig, "Steepfile"=>"target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n", "config/sigfactory.rb"=>"Sigfactory.infer_types = true\n")
      files.each { |p,t| q=File.join(d,p); FileUtils.mkdir_p(File.dirname(q)); File.write(q,t) }
      real = system(RbConfig.ruby, "-W0", "-I#{d}/lib", "-e", "require 'desk'; exit((#{wrong}) ? 0 : 1)", chdir: d, err: File::NULL)
      s, o, e = Shop.sigfactory(d, "assumed", "--leaks", "--json")
      f.puts "== #{name} (#{real ? "breaks" : "holds"}) status #{s}"
      o.lines.each { |l| r=JSON.parse(l); f.puts "  #{r.values_at("subject","kind","at","what").inspect}" }
      f.puts "  ! #{e.lines.last}" if s != 0
    end
  end
end

require "tmpdir";require "fileutils";require "open3"
load File.join(__dir__,ARGV[1]||"forms.rb"); wt=ARGV[0]
Dir.mktmpdir{|r| File.write("#{r}/desk.gemspec","Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n"); FileUtils.mkdir_p(["#{r}/lib","#{r}/config"]); File.write("#{r}/lib/desk.rb",TEXT); File.write("#{r}/config/sigfactory.rb","Sigfactory.infer_types = true\n")
 %w[init rbs].each{|c| o,s=Open3.capture2e("bundle","exec","ruby","-I#{wt}/lib","#{wt}/exe/sigfactory",c,chdir:r); puts o unless s.success?}
 o,=Open3.capture2e("bundle","exec","ruby","-I#{wt}/lib","#{wt}/exe/sigfactory","check","--no-baseline",chdir:r)
 puts Dir["#{r}/sig/**/*.rbs"].map{File.read(_1)}.join[0,1500], o if ENV["V"]
 L=TEXT.lines
 o.scan(/^lib\/desk\.rb:(\d+):(.*)/){|n,m| puts "#{L.first(n.to_i).join.scan(/def (\w+)/).flatten.last}: #{m[0,170]}"}; puts o.lines.last}

# bin/rails runner real.rb: the value that Ruby gives for each form of the environment it runs in
require File.expand_path("forms.rb", __dir__)
FORMS.select{_1[:env]==Rails.env}.each{|f| pid=fork{ v=(eval(f[:run]) rescue "ERR #{$!.class} #{$!.message[0,90]}"); puts "R\t#{f[:name]}\t#{v.class}\t#{v.inspect[0,70]}"; $stdout.flush; exit!(0)}; Process.wait(pid)}

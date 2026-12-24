load File.join(__dir__, "forms.rb")
FORMS.each { |n, f| pid = fork { f.each_value { |t| Object.class_eval(t) }; r = begin; Desk.new.serve; rescue Exception; $!.class.to_s + " " + $!.message[0, 80]; end; $stdout.puts "real #{n}: #{r.inspect}"; $stdout.flush; exit! }; Process.wait pid }

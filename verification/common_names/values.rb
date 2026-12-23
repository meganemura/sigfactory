# frozen_string_literal: true

# Runs each form of shop_cases.rb in a booted shop, each in a process of its
# own, and prints what it gives: `bin/rails runner values.rb`.
src=File.read(File.join(File.dirname(File.expand_path(__FILE__)), "shop_cases.rb")); eval(src[/^FORMS = .*?^\]\.freeze/m])
FORMS.each{|n,b,r,x,v| pid=fork{ begin; eval(b,TOPLEVEL_BINDING); x=eval(x); g=eval(r,binding); puts "#{n}: #{g.class} #{g.inspect[0,50]}"; rescue Exception; puts "#{n}: RAISED #{$!.class} #{$!.message[0,90]}"; end; $stdout.flush; exit!}; Process.wait pid}

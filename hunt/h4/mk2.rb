require "fileutils"; require "/tmp/h4/ctl2.rb"
d = "/tmp/shopd"
Dir["#{d}/app/**/j*"].each { |f| FileUtils.rm_r(f) if File.exist?(f) && File.basename(f) =~ /\Aj\d+/ }
K.each_with_index { |(s, _), i|
  s.split(/^end\n(?=class|module)/).then { |ps| ps[0..-2].map { _1 + "end\n" } + [ps[-1]+"\n"] }.each { |x|
    n = x[/\A(?:class |module )?(\w+)/, 1]; f = n =~ /Job/ ? "jobs" : n =~ /Mailer/ ? "mailers" : "models"
    FileUtils.mkdir_p "#{d}/app/#{f}"
    u = n.sub(/\AJ(\d+)/) { "J#{$1}_" }.chomp("_").then { _1.gsub(/([a-z])([A-Z])/, '\1_\2').downcase }
    u = n.gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
    File.write "#{d}/app/#{f}/#{u}.rb", x } }
File.write "#{d}/config/routes.rb", "Rails.application.routes.draw do\n  resources :orders, only: :show\nend\n"

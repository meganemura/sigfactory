require "fileutils"; require "/tmp/h4/ctl3.rb"
d = "/tmp/shopc"
Dir["#{d}/app/**/j*", "#{d}/sig/j*"].each { |f| FileUtils.rm_r(f) if File.exist?(f) && File.basename(f) =~ /\Aj\d+/ }
w = ->(p, t) { FileUtils.mkdir_p File.dirname("#{d}/#{p}"); File.write "#{d}/#{p}", t + "\n" }
C.each_with_index { |(s, v, _, x), i|
  w["app/controllers/j#{i}_controller.rb", "class J#{i}Controller < ApplicationController\n  #{s}\nend"]
  v.each { |n, t| w[File.expand_path("/app/views/j#{i}/#{n}.html.erb").delete_prefix("/"), t] }; x.each { |a, b| w[a, b] } }
w["config/routes.rb", "Rails.application.routes.draw do\n  resources :orders, only: :show\n#{C.each_index.map { "  resources :j#{_1}, only: %i[index show]\n" }.join}end"]

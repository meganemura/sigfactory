require "fileutils"
require "/tmp/h4/ctl.rb"
d = "/tmp/shopc"
Dir["#{d}/app/**/j*", "#{d}/sig/sigfactory/**/j*"].each { |f| FileUtils.rm_r(f) if File.exist?(f) && File.basename(f) =~ /\Aj\d+/ }
FileUtils.mkdir_p ["#{d}/app/controllers", "#{d}/app/views"]
File.write "#{d}/app/controllers/application_controller.rb", "class ApplicationController < ActionController::Base\n  skip_forgery_protection\nend\n"
C.each_with_index { |(s, v, _), i|
  File.write "#{d}/app/controllers/j#{i}_controller.rb", "class J#{i}Controller < ApplicationController\n  #{s}\nend\n"
  v.each { |n, t| FileUtils.mkdir_p "#{d}/app/views/j#{i}"; File.write "#{d}/app/views/j#{i}/#{n}.html.erb", t } }
File.write "#{d}/config/routes.rb", "Rails.application.routes.draw do\n  resources :orders, only: :show\n#{C.each_index.map { "  resources :j#{_1}\n" }.join}end\n"

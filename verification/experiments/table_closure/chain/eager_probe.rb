# frozen_string_literal: true

# Only run via Rails runner in the isolated fixed test environment.
require "/runbox/source/lib/sigfactory/reflect"
abort unless Rails.env.test?
root = Rails.root.to_s
roots = Sigfactory::Reflect.autoload_roots(root)
Sigfactory::SchemaFile.install
Sigfactory::Reflect.record
load "config/sigfactory.rb" if File.file?("config/sigfactory.rb")
Sigfactory::Reflect.eager_load(root,roots)
hooks = ActiveSupport.instance_variable_get(:@load_hooks) || {}
ran = ActiveSupport.instance_variable_get(:@loaded) || {}
pending = hooks.filter_map { |key,list| [key,list.size] if Array(ran[key]).empty? && !list.empty? }
File.write("/runbox/out/load.json",JSON.generate([roots,$LOADED_FEATURES,pending,Rails.env.to_s]))
require "/runbox/source/lib/sigfactory/booted/lookup"
Sigfactory::Lookup.write("/runbox/out/table.json")

# frozen_string_literal: true

source "https://rubygems.org"

gemspec

gem "minitest", "6.0.6"

gem "hegeltest", "0.5.8"

# A release checks lib/ with Steep against the signatures rbs-inline writes. Steep
# is also the runtime dependency; this pins the version the tests run.
group :types do
  gem "steep", "2.2.0", require: false
  gem "rbs-inline", "0.14.0", require: false
end

# scarp checks what Steep checks, sooner, and has a binary for some
# platforms only, so sigfactory uses it where it is installed and does not
# depend on it. The tests run with it where the bundle holds it.
group :scarp do
  gem "scarp", "0.4.12", require: false
end

# mutineer breaks a rule in small ways and asks whether its test notices. It is
# run by hand on changed lines, and no job of CI stands on it.
group :mutants do
  gem "mutineer", "1.12.0", require: false
end

# CI holds what sigfactory reads of Grape APIs to real requests
# (verification/grape/), and the shop has no API of its own to do it with.
group :grape do
  # Grape needs it, and the collection of test/fixture/collection locks this
  # version: with another, rbs warns on every load.
  gem "bigdecimal", "4.1.3", require: false
  gem "grape", "4.1.0", require: false
  gem "grape-entity", "1.1.0", require: false
end

# CI holds the types of GraphQL arguments to real queries
# (verification/graphql/).
group :graphql do
  gem "graphql", "2.6.16", require: false
end

require "rspec/core/rake_task"

RSpec::Core::RakeTask.new

task default: :spec

# Run specs before Bundler builds, tags, and publishes the gem.
task release: :spec
require "bundler/gem_tasks"

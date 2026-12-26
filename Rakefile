require 'rake'

Dir.glob(File.expand_path('lib/tasks/*.rake', __dir__)).each { |r| load r }

desc 'Run synora_helpdesk plugin tests (must be executed inside a Redmine installation)'
task :test do
  redmine_root = ENV['REDMINE_ROOT'] || File.expand_path('../..', __dir__)
  Dir.chdir(redmine_root) do
    sh 'bundle', 'exec', 'rake', 'redmine:plugins:test', 'NAME=synora_helpdesk'
  end
end

task default: :test

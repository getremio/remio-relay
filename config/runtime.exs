import Config

if config_env() == :prod do
  {:ok, operations} = RemioRelay.Config.load()

  config :remio_relay,
    runtime: operations
end

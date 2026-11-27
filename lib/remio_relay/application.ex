defmodule RemioRelay.Application do
  use Application

  @impl true
  def start(_type, _args) do
    config = RemioRelay.RuntimeConfig.boot()

    children = [
      {DNSCluster, query: config.cluster_query || :ignore},
      RemioRelay.StaticCluster,
      RemioRelay.Metrics,
      RemioRelay.Placement,
      RemioRelay.RuntimeSupervisor
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: RemioRelay.Supervisor)
  end
end

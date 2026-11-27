defmodule RemioRelay.Operations do
  @moduledoc """
  Platform-neutral HTTP operations contract.

  `GET /health` reports liveness, `GET /ready` reports whether new relay work
  may be admitted, and `GET /metrics` exposes a small Prometheus-compatible
  surface. A drain is activated through `RemioRelay.Drain.begin/0`; it never
  depends on a deployment provider's control plane.
  """
  @behaviour :cowboy_handler

  @impl true
  def init(request, options) do
    {status, content_type, body} = response(:cowboy_req.path(request), options)

    request =
      :cowboy_req.reply(
        status,
        %{"content-type" => content_type},
        body,
        request
      )

    {:ok, request, nil}
  end

  def response(path), do: response(path, live_options())

  def response(path, %RemioRelay.Config{} = config),
    do: response(path, RemioRelay.Listener.handler_options(fn -> config end))

  def response("/health", _options), do: {200, "application/json", ~s({"status":"ok"})}

  def response("/ready", %{config: config, connection_budget: budget}) do
    if ready?(config.(), capacity_status(budget)) do
      {200, "application/json", ~s({"status":"ready"})}
    else
      {503, "application/json", ~s({"status":"unready"})}
    end
  end

  def response("/metrics", %{config: config, connection_budget: budget}) do
    capacity_status = capacity_status(budget)

    body =
      [
        "# HELP remio_relay_ready Whether this node admits new relay work.",
        "# TYPE remio_relay_ready gauge",
        "remio_relay_ready #{if(ready?(config.(), capacity_status), do: 1, else: 0)}",
        "# HELP remio_relay_draining Whether this node is draining.",
        "# TYPE remio_relay_draining gauge",
        "remio_relay_draining #{if(draining?(), do: 1, else: 0)}",
        RemioRelay.Metrics.render(capacity_status)
      ]
      |> Enum.join("\n")
      |> Kernel.<>("\n")

    {200, "text/plain; version=0.0.4", body}
  end

  def response(_path, _config), do: {404, "text/plain", "not found\n"}

  @doc "Reports whether this node admits new relay work, as `GET /ready` does."
  def ready? do
    %{config: config, connection_budget: budget} = live_options()
    ready?(config.(), capacity_status(budget))
  end

  defp draining?, do: RemioRelay.Drain.draining?()

  defp ready?(config, capacity_status) do
    ready_without_capacity?(config) and ready_capacity?(capacity_status)
  end

  defp ready_without_capacity?(config),
    do: not draining?() and RemioRelay.Ownership.ready?(config.minimum_cluster_size)

  defp ready_capacity?({:available, %{admission: :open}}), do: true
  defp ready_capacity?(_unavailable_or_closed), do: false

  defp capacity_status(budget) do
    {namespace, limit} = budget.()
    RemioRelay.Capacity.status(namespace, limit)
  end

  # The options of the production listener.
  defp live_options,
    do: RemioRelay.Listener.handler_options(&RemioRelay.RuntimeConfig.current/0)
end

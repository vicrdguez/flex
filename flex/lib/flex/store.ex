defmodule Flex.Store do
  @moduledoc "Stores prepared directories as immutable, Git-compatible Artifacts."

  import Bitwise

  @identifier ~r/\A[A-Za-z0-9._+-]+\z/

  @type reason ::
          {:invalid_input, term()}
          | {:unsupported_entry, String.t()}
          | {:corrupt_artifact, Path.t()}
          | {:filesystem, Path.t(), File.posix()}

  @spec put(Path.t(), Path.t(), String.t(), String.t()) ::
          {:ok, %{tree_hash: String.t(), path: Path.t()}} | {:error, reason()}
  def put(store_root, source_dir, name, version) do
    with :ok <- validate_identifier(name, :name),
         :ok <- validate_identifier(version, :version),
         :ok <- validate_source(source_dir),
         :ok <- validate_store_root(store_root, source_dir) do
      store = Path.expand(store_root)
      staging = Path.join(store, ".staging")

      with :ok <- ensure_directory(store, 0o700),
           :ok <- ensure_directory(staging, 0o700) do
        with_stage(staging, &materialize(&1, store, source_dir, name, version))
      end
    end
  end

  defp validate_identifier(value, field) do
    if is_binary(value) and String.valid?(value) and Regex.match?(@identifier, value) do
      :ok
    else
      {:error, {:invalid_input, field}}
    end
  end

  defp validate_source(path) when is_binary(path) do
    case File.lstat(path) do
      {:ok, %{type: :directory}} -> :ok
      {:ok, _stat} -> {:error, {:invalid_input, :source_not_directory}}
      {:error, :enoent} -> {:error, {:invalid_input, :source_not_directory}}
      {:error, reason} -> filesystem(path, reason)
    end
  end

  defp validate_source(_path), do: {:error, {:invalid_input, :source_not_directory}}

  defp validate_store_root(path, source) when is_binary(path) do
    store = Path.expand(path)

    with {:ok, resolved_store} <- resolve_path(store),
         {:ok, resolved_source} <- resolve_path(source),
         {:ok, same_ancestor?} <- same_file_ancestor?(resolved_store, resolved_source) do
      relative = Path.relative_to(resolved_store, resolved_source)

      cond do
        same_ancestor? or relative == "." or
            (Path.type(relative) == :relative and relative != ".." and
               not String.starts_with?(relative, "../")) ->
          {:error, {:invalid_input, :store_root_overlaps_source}}

        true ->
          case File.lstat(store) do
            {:ok, %{type: :directory}} -> :ok
            {:ok, _stat} -> {:error, {:invalid_input, :store_root_not_directory}}
            {:error, :enoent} -> :ok
            {:error, reason} -> filesystem(path, reason)
          end
      end
    end
  end

  defp validate_store_root(_path, _source),
    do: {:error, {:invalid_input, :store_root_not_directory}}

  defp same_file_ancestor?(path, source) do
    with {:ok, stat} <- filesystem_result(File.stat(source), source) do
      ancestor_has_identity?(path, {stat.major_device, stat.inode})
    end
  end

  defp ancestor_has_identity?(path, identity) do
    parent = Path.dirname(path)

    case File.stat(path) do
      {:ok, stat} when {stat.major_device, stat.inode} == identity ->
        {:ok, true}

      {:ok, _stat} when parent != path ->
        ancestor_has_identity?(parent, identity)

      {:ok, _stat} ->
        {:ok, false}

      {:error, :enoent} when parent != path ->
        ancestor_has_identity?(parent, identity)

      {:error, :enoent} ->
        {:ok, false}

      {:error, reason} ->
        filesystem(path, reason)
    end
  end

  defp resolve_path(path, followed_links \\ 0) do
    [root | parts] = path |> Path.absname() |> Path.split()
    resolve_path(root, parts, followed_links)
  end

  defp resolve_path(path, [], _followed_links), do: {:ok, path}

  defp resolve_path(path, ["." | parts], followed_links),
    do: resolve_path(path, parts, followed_links)

  defp resolve_path(path, [".." | parts], followed_links),
    do: resolve_path(Path.dirname(path), parts, followed_links)

  defp resolve_path(path, [part | parts], followed_links) do
    candidate = Path.join(path, part)

    case File.lstat(candidate) do
      {:ok, %{type: :symlink}} when followed_links < 40 ->
        with {:ok, target} <- filesystem_result(File.read_link(candidate), candidate) do
          target = Path.absname(target, Path.dirname(candidate))
          resolve_path(Path.join([target | parts]), followed_links + 1)
        end

      {:ok, %{type: :symlink}} ->
        filesystem(candidate, :eloop)

      {:ok, _stat} ->
        resolve_path(candidate, parts, followed_links)

      {:error, :enoent} ->
        {:ok, Path.join([candidate | parts])}

      {:error, reason} ->
        filesystem(candidate, reason)
    end
  end

  defp with_stage(staging, materialize) do
    stage = Path.join(staging, Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false))

    case File.mkdir(stage) do
      :ok ->
        result =
          case chmod(stage, 0o700) do
            :ok -> materialize.(stage)
            error -> error
          end

        case cleanup(stage) do
          :ok -> result
          error -> error
        end

      {:error, :eexist} ->
        with_stage(staging, materialize)

      {:error, reason} ->
        filesystem(stage, reason)
    end
  end

  defp materialize(stage, store, source, name, version) do
    with :ok <- copy_contents(source, stage, ""),
         {:ok, digest} <- hash_tree(stage),
         tree_hash = Base.encode16(digest, case: :lower),
         path = Path.join(store, "#{tree_hash}-#{name}-#{version}"),
         # Keep the staged root at 0700; publication ends with the atomic rename.
         :ok <- normalize_contents(stage),
         :ok <- publish(stage, path, digest) do
      {:ok, %{tree_hash: tree_hash, path: path}}
    end
  end

  defp publish(stage, path, expected_digest) do
    case File.lstat(path) do
      {:ok, _stat} -> verify_existing(path, expected_digest)
      {:error, :enoent} -> publish_new(stage, path, expected_digest)
      {:error, reason} -> filesystem(path, reason)
    end
  end

  defp publish_new(stage, path, expected_digest) do
    case File.rename(stage, path) do
      :ok -> :ok
      {:error, reason} -> verify_race_winner(path, expected_digest, reason)
    end
  end

  defp verify_race_winner(path, expected_digest, rename_reason) do
    case File.lstat(path) do
      {:ok, _stat} -> verify_existing(path, expected_digest)
      {:error, :enoent} -> filesystem(path, rename_reason)
      {:error, reason} -> filesystem(path, reason)
    end
  end

  defp verify_existing(path, expected_digest) do
    case File.lstat(path) do
      {:ok, %{type: :directory}} ->
        case hash_tree(path) do
          {:ok, ^expected_digest} ->
            with :ok <- normalize_contents(path), do: chmod(path, 0o700)

          {:ok, _other_digest} ->
            {:error, {:corrupt_artifact, path}}

          {:error, {:unsupported_entry, _entry}} ->
            {:error, {:corrupt_artifact, path}}

          error ->
            error
        end

      {:ok, _stat} ->
        {:error, {:corrupt_artifact, path}}

      {:error, reason} ->
        filesystem(path, reason)
    end
  end

  defp ensure_directory(path, mode) do
    case File.lstat(path) do
      {:ok, %{type: :directory}} ->
        chmod(path, mode)

      {:ok, _stat} ->
        filesystem(path, :enotdir)

      {:error, :enoent} ->
        case File.mkdir_p(path) do
          :ok -> ensure_directory(path, mode)
          {:error, reason} -> filesystem(path, reason)
        end

      {:error, reason} ->
        filesystem(path, reason)
    end
  end

  defp make_directory(path, mode) do
    case File.mkdir(path) do
      :ok -> chmod(path, mode)
      {:error, reason} -> filesystem(path, reason)
    end
  end

  defp copy_contents(source, destination, relative) do
    case File.ls(source) do
      {:ok, names} ->
        Enum.reduce_while(names, :ok, fn name, :ok ->
          source_path = Path.join(source, name)
          destination_path = Path.join(destination, name)
          entry_relative = if relative == "", do: name, else: Path.join(relative, name)

          case copy_entry(source_path, destination_path, entry_relative) do
            :ok -> {:cont, :ok}
            error -> {:halt, error}
          end
        end)

      {:error, reason} ->
        filesystem(source, reason)
    end
  end

  defp copy_entry(source, destination, relative) do
    case File.lstat(source) do
      {:ok, %{type: :directory}} ->
        with :ok <- make_directory(destination, 0o700) do
          copy_contents(source, destination, relative)
        end

      {:ok, %{type: :regular, mode: mode}} ->
        with :ok <- filesystem_result(File.cp(source, destination), source) do
          chmod(destination, if(band(mode, 0o111) == 0, do: 0o600, else: 0o700))
        end

      {:ok, %{type: :symlink}} ->
        with {:ok, target} <- filesystem_result(File.read_link(source), source),
             :ok <- filesystem_result(File.ln_s(target, destination), destination) do
          :ok
        end

      {:ok, _stat} ->
        {:error, {:unsupported_entry, relative}}

      {:error, reason} ->
        filesystem(source, reason)
    end
  end

  defp hash_tree(path) do
    with {:ok, names} <- list(path),
         {:ok, entries} <- hash_entries(path, names) do
      body =
        entries
        |> Enum.sort_by(fn {name, directory?, _entry} ->
          name <> if(directory?, do: "/", else: <<0>>)
        end)
        |> Enum.map(fn {_name, _directory?, entry} -> entry end)

      {:ok, hash_object("tree", body)}
    end
  end

  defp hash_entries(path, names) do
    Enum.reduce_while(names, {:ok, []}, fn name, {:ok, entries} ->
      entry_path = Path.join(path, name)

      case hash_entry(entry_path, name) do
        {:ok, entry} -> {:cont, {:ok, [entry | entries]}}
        error -> {:halt, error}
      end
    end)
  end

  defp hash_entry(path, name) do
    case File.lstat(path) do
      {:ok, %{type: :directory}} ->
        with {:ok, digest} <- hash_tree(path) do
          {:ok, {name, true, ["40000 ", name, 0, digest]}}
        end

      {:ok, %{type: :regular, mode: mode, size: size}} ->
        with {:ok, digest} <- hash_file(path, size) do
          file_mode = if band(mode, 0o111) == 0, do: "100644 ", else: "100755 "
          {:ok, {name, false, [file_mode, name, 0, digest]}}
        end

      {:ok, %{type: :symlink}} ->
        with {:ok, target} <- filesystem_result(File.read_link(path), path) do
          {:ok, {name, false, ["120000 ", name, 0, hash_object("blob", target)]}}
        end

      {:ok, _stat} ->
        {:error, {:unsupported_entry, path}}

      {:error, reason} ->
        filesystem(path, reason)
    end
  end

  defp hash_file(path, size) do
    case File.open(path, [:read, :binary]) do
      {:ok, file} ->
        context = :crypto.hash_init(:sha256)
        context = :crypto.hash_update(context, ["blob ", Integer.to_string(size), 0])
        result = hash_chunks(file, context, path)
        File.close(file)
        result

      {:error, reason} ->
        filesystem(path, reason)
    end
  end

  defp hash_chunks(file, context, path) do
    case IO.binread(file, 64 * 1024) do
      bytes when is_binary(bytes) -> hash_chunks(file, :crypto.hash_update(context, bytes), path)
      :eof -> {:ok, :crypto.hash_final(context)}
      {:error, reason} -> filesystem(path, reason)
    end
  end

  defp hash_object(type, body) do
    size = IO.iodata_length(body)
    :crypto.hash(:sha256, [type, " ", Integer.to_string(size), 0, body])
  end

  defp normalize_contents(path) do
    with {:ok, names} <- list(path) do
      normalize_children(path, names)
    end
  end

  defp normalize(path) do
    case File.lstat(path) do
      {:ok, %{type: :directory}} ->
        with {:ok, names} <- list(path),
             :ok <- normalize_children(path, names) do
          chmod(path, 0o555)
        end

      {:ok, %{type: :regular, mode: mode}} ->
        chmod(path, if(band(mode, 0o111) == 0, do: 0o444, else: 0o555))

      {:ok, %{type: :symlink}} ->
        :ok

      {:ok, _stat} ->
        {:error, {:unsupported_entry, path}}

      {:error, reason} ->
        filesystem(path, reason)
    end
  end

  defp normalize_children(path, names) do
    Enum.reduce_while(names, :ok, fn name, :ok ->
      case normalize(Path.join(path, name)) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp list(path), do: filesystem_result(File.ls(path), path)
  defp chmod(path, mode), do: filesystem_result(File.chmod(path, mode), path)

  defp filesystem_result(:ok, _path), do: :ok
  defp filesystem_result({:ok, value}, _path), do: {:ok, value}
  defp filesystem_result({:error, reason}, path), do: filesystem(path, reason)

  defp cleanup(path) do
    case File.lstat(path) do
      {:ok, %{type: :directory}} ->
        with :ok <- make_writable(path) do
          case File.rm_rf(path) do
            {:ok, _removed} -> :ok
            {:error, reason, failed_path} -> filesystem(failed_path, reason)
          end
        end

      {:ok, _stat} ->
        case File.rm(path) do
          :ok -> :ok
          {:error, reason} -> filesystem(path, reason)
        end

      {:error, :enoent} ->
        :ok

      {:error, reason} ->
        filesystem(path, reason)
    end
  end

  defp make_writable(path) do
    case File.lstat(path) do
      {:ok, %{type: :directory}} ->
        with :ok <- chmod(path, 0o700),
             {:ok, names} <- list(path) do
          Enum.reduce_while(names, :ok, fn name, :ok ->
            case make_writable(Path.join(path, name)) do
              :ok -> {:cont, :ok}
              error -> {:halt, error}
            end
          end)
        end

      {:ok, %{type: :regular}} ->
        chmod(path, 0o600)

      {:ok, _stat} ->
        :ok

      {:error, :enoent} ->
        :ok

      {:error, reason} ->
        filesystem(path, reason)
    end
  end

  defp filesystem(path, reason), do: {:error, {:filesystem, path, reason}}
end

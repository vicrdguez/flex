defmodule Flex.StoreTest do
  use ExUnit.Case, async: true

  import Bitwise

  setup do
    root = Path.join(System.tmp_dir!(), "flex-store-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)

    on_exit(fn ->
      System.cmd("chmod", ["-R", "u+w", root], stderr_to_stdout: true)
      File.rm_rf!(root)
    end)

    %{root: root, source: Path.join(root, "source"), store: Path.join(root, "store")}
  end

  test "publishes a Git-compatible immutable Artifact", %{
    root: root,
    source: source,
    store: store
  } do
    File.mkdir_p!(Path.join(source, "bin"))
    File.mkdir_p!(Path.join(source, ".git"))
    File.write!(Path.join(source, "bin/tool"), "#!/bin/sh\necho flex\n")
    File.chmod!(Path.join(source, "bin/tool"), 0o751)
    File.write!(Path.join(source, "data"), "artifact bytes")
    File.chmod!(Path.join(source, "data"), 0o640)
    File.ln!(Path.join(source, "data"), Path.join(source, "hard-link"))
    File.write!(Path.join(source, ".git/HEAD"), "ref: refs/heads/main\n")
    File.ln_s!("/outside/absolute", Path.join(source, "absolute-link"))
    File.ln_s!("../../outside", Path.join(source, "escaping-link"))
    File.ln_s!("missing", Path.join(source, "dangling-link"))

    expected_hash = git_tree_hash(source, Path.join(root, "oracle"))

    assert {:ok, %{tree_hash: ^expected_hash, path: path}} =
             Flex.Store.put(store, source, "tool", "1.2.3")

    assert path == Path.join(Path.expand(store), "#{expected_hash}-tool-1.2.3")
    assert File.read!(Path.join(path, "bin/tool")) == "#!/bin/sh\necho flex\n"
    assert File.read!(Path.join(path, "data")) == "artifact bytes"
    assert File.read!(Path.join(path, ".git/HEAD")) == "ref: refs/heads/main\n"
    assert File.read_link!(Path.join(path, "absolute-link")) == "/outside/absolute"
    assert File.read_link!(Path.join(path, "escaping-link")) == "../../outside"
    assert File.read_link!(Path.join(path, "dangling-link")) == "missing"

    refute File.stat!(Path.join(path, "data")).inode ==
             File.stat!(Path.join(path, "hard-link")).inode

    assert mode(store) == 0o700
    assert mode(path) == 0o700
    assert mode(Path.join(path, "bin")) == 0o555
    assert mode(Path.join(path, "bin/tool")) == 0o555
    assert mode(Path.join(path, "data")) == 0o444
    assert mode(Path.join(path, ".git/HEAD")) == 0o444

    assert File.read!(Path.join(source, "data")) == "artifact bytes"
    assert mode(Path.join(source, "bin/tool")) == 0o751
    assert mode(Path.join(source, "data")) == 0o640
  end

  test "includes empty directories in Artifact identity", %{root: root, store: store} do
    empty_source = Path.join(root, "empty-source")
    directory_source = Path.join(root, "directory-source")
    File.mkdir_p!(empty_source)
    File.mkdir_p!(Path.join(directory_source, "empty"))

    assert {:ok, %{tree_hash: empty_hash}} =
             Flex.Store.put(store, empty_source, "empty", "1.0")

    assert {:ok, %{tree_hash: directory_hash, path: path}} =
             Flex.Store.put(store, directory_source, "with-empty-dir", "1.0")

    refute empty_hash == directory_hash

    assert directory_hash ==
             "9fc689a402e1fd0bf84615acc428a0fb714b36fe32941d3846e7460f77e5e8e5"

    assert File.dir?(Path.join(path, "empty"))
  end

  test "rejects invalid Store inputs without publishing an Artifact", %{
    root: root,
    source: source
  } do
    File.mkdir_p!(source)
    File.write!(Path.join(root, "source-file"), "not a directory")
    File.ln_s!(source, Path.join(root, "source-link"))
    File.write!(Path.join(root, "store-file"), "not a directory")

    cases = [
      {Path.join(root, "store-1"), Path.join(root, "missing"), "tool", "1.0"},
      {Path.join(root, "store-2"), Path.join(root, "source-file"), "tool", "1.0"},
      {Path.join(root, "store-3"), Path.join(root, "source-link"), "tool", "1.0"},
      {Path.join(root, "store-4"), source, "", "1.0"},
      {Path.join(root, "store-5"), source, "bad/name", "1.0"},
      {Path.join(root, "store-6"), source, "tool", ""},
      {Path.join(root, "store-7"), source, "tool", "bad/version"},
      {Path.join(root, "store-file"), source, "tool", "1.0"}
    ]

    for {store, invalid_source, name, version} <- cases do
      assert {:error, {:invalid_input, _detail}} =
               Flex.Store.put(store, invalid_source, name, version)

      assert published_paths(store) == []
    end
  end

  test "rejects a Store root inside the source without changing the source", %{
    source: source
  } do
    File.mkdir_p!(source)

    assert Flex.Store.put(Path.join(source, "store"), source, "tool", "1.0") ==
             {:error, {:invalid_input, :store_root_overlaps_source}}

    assert File.ls!(source) == []
  end

  describe "put/4 overlap validation" do
    test "rejects a case-equivalent Store root inside the source", %{root: root} do
      source = Path.join(root, "Source")
      case_equivalent_store = Path.join(root, "source/store")
      File.mkdir_p!(source)

      case File.dir?(Path.dirname(case_equivalent_store)) do
        true ->
          assert Flex.Store.put(case_equivalent_store, source, "tool", "1.0") ==
                   {:error, {:invalid_input, :store_root_overlaps_source}}

          assert File.ls!(source) == []

        false ->
          :ok
      end
    end
  end

  test "rejects a Store root inside the source through a symlinked ancestor", %{
    root: root,
    source: source
  } do
    File.mkdir_p!(source)
    source_alias = Path.join(root, "source-alias")
    File.ln_s!(source, source_alias)

    assert Flex.Store.put(Path.join(source_alias, "store"), source, "tool", "1.0") ==
             {:error, {:invalid_input, :store_root_overlaps_source}}

    assert File.ls!(source) == []
  end

  test "resolves parent components after preceding symlinks when checking overlap", %{
    root: root,
    source: source
  } do
    File.mkdir_p!(Path.join(source, "child"))
    File.ln_s!(Path.join(source, "child"), Path.join(root, "hop"))
    source_alias = Path.join(root, "source-alias")
    File.ln_s!("hop/..", source_alias)

    assert Flex.Store.put(Path.join(source_alias, "store"), source, "tool", "1.0") ==
             {:error, {:invalid_input, :store_root_overlaps_source}}

    assert File.ls!(source) == ["child"]
  end

  test "rejects unsupported entries and removes the call's staging directory", %{
    source: source,
    store: store
  } do
    File.mkdir_p!(Path.join(source, "run"))
    fifo = Path.join(source, "run/pipe")
    {_, 0} = System.cmd("mkfifo", [fifo], stderr_to_stdout: true)

    assert Flex.Store.put(store, source, "tool", "1.0") ==
             {:error, {:unsupported_entry, "run/pipe"}}

    assert published_paths(store) == []
    assert File.ls!(Path.join(store, ".staging")) == []
  end

  test "reuses a completed Artifact", %{source: source, store: store} do
    File.mkdir_p!(source)
    File.write!(Path.join(source, "tool"), "same bytes")

    assert {:ok, first} = Flex.Store.put(store, source, "tool", "1.0")
    assert Flex.Store.put(store, source, "tool", "1.0") == {:ok, first}
    assert published_paths(store) == [Path.basename(first.path)]
  end

  test "concurrent puts converge on one Artifact and clean losing stages", %{
    source: source,
    store: store
  } do
    File.mkdir_p!(source)
    File.write!(Path.join(source, "tool"), :binary.copy("artifact", 128 * 1024))
    caller = self()

    tasks =
      for _ <- 1..8 do
        Task.async(fn ->
          send(caller, {:ready, self()})
          receive do: (:go -> Flex.Store.put(store, source, "tool", "1.0"))
        end)
      end

    pids =
      for _ <- tasks do
        assert_receive {:ready, pid}
        pid
      end

    Enum.each(pids, &send(&1, :go))
    results = Task.await_many(tasks, 10_000)

    assert [result] = Enum.uniq(results)
    assert {:ok, %{path: path}} = result
    assert published_paths(store) == [Path.basename(path)]
    assert File.ls!(Path.join(store, ".staging")) == []
  end

  test "keeps readable paths distinct from content identity", %{source: source, store: store} do
    File.mkdir_p!(source)
    File.write!(Path.join(source, "tool"), "same content")

    assert {:ok, first} = Flex.Store.put(store, source, "tool", "1.0")
    assert {:ok, second} = Flex.Store.put(store, source, "renamed-tool", "2.0")

    assert first.tree_hash == second.tree_hash
    refute first.path == second.path

    assert Enum.sort(published_paths(store)) ==
             Enum.sort([Path.basename(first.path), Path.basename(second.path)])
  end

  test "repairs writable permission drift in a valid Artifact", %{source: source, store: store} do
    File.mkdir_p!(Path.join(source, "bin"))
    File.write!(Path.join(source, "bin/tool"), "executable")
    File.chmod!(Path.join(source, "bin/tool"), 0o755)
    File.write!(Path.join(source, "data"), "read only")

    assert {:ok, artifact} = Flex.Store.put(store, source, "tool", "1.0")

    File.chmod!(artifact.path, 0o777)
    File.chmod!(Path.join(artifact.path, "bin"), 0o755)
    File.chmod!(Path.join(artifact.path, "bin/tool"), 0o755)
    File.chmod!(Path.join(artifact.path, "data"), 0o644)

    assert Flex.Store.put(store, source, "tool", "1.0") == {:ok, artifact}
    assert mode(artifact.path) == 0o700
    assert mode(Path.join(artifact.path, "bin")) == 0o555
    assert mode(Path.join(artifact.path, "bin/tool")) == 0o555
    assert mode(Path.join(artifact.path, "data")) == 0o444
  end

  test "refuses corrupted existing Artifact content", %{source: source, store: store} do
    File.mkdir_p!(source)
    File.write!(Path.join(source, "tool"), "original")
    assert {:ok, artifact} = Flex.Store.put(store, source, "tool", "1.0")

    stored_file = Path.join(artifact.path, "tool")
    File.chmod!(stored_file, 0o644)
    File.write!(stored_file, "corrupted")
    File.chmod!(stored_file, 0o444)

    assert Flex.Store.put(store, source, "tool", "1.0") ==
             {:error, {:corrupt_artifact, artifact.path}}

    assert File.read!(stored_file) == "corrupted"
    assert published_paths(store) == [Path.basename(artifact.path)]
    assert File.ls!(Path.join(store, ".staging")) == []
  end

  defp published_paths(store) do
    case File.ls(store) do
      {:ok, names} -> Enum.reject(names, &(&1 == ".staging"))
      {:error, :enoent} -> []
      {:error, :enotdir} -> []
    end
  end

  defp mode(path), do: band(File.stat!(path).mode, 0o777)

  defp git_tree_hash(source, repo) do
    File.mkdir_p!(repo)
    {_, 0} = System.cmd("git", ["init", "--quiet", "--object-format=sha256"], cd: repo)
    git_tree(source, repo)
  end

  defp git_tree(directory, repo) do
    entries =
      directory
      |> File.ls!()
      |> Enum.map(fn name -> git_entry(Path.join(directory, name), name, repo) end)

    input = Path.join(repo, "mktree-#{System.unique_integer([:positive])}")
    File.write!(input, entries)

    {hash, 0} =
      System.cmd("sh", ["-c", ~S[git mktree -z < "$1"], "sh", input],
        cd: repo,
        stderr_to_stdout: true
      )

    File.rm!(input)
    String.trim(hash)
  end

  defp git_entry(path, name, repo) do
    stat = File.lstat!(path)

    case stat.type do
      :directory ->
        ["040000 tree ", git_tree(path, repo), "\t", name, 0]

      :regular ->
        mode = if band(stat.mode, 0o111) == 0, do: "100644", else: "100755"
        [mode, " blob ", git_blob(File.read!(path), repo), "\t", name, 0]

      :symlink ->
        ["120000 blob ", git_blob(File.read_link!(path), repo), "\t", name, 0]
    end
  end

  defp git_blob(bytes, repo) do
    input = Path.join(repo, "blob-#{System.unique_integer([:positive])}")
    File.write!(input, bytes)
    {hash, 0} = System.cmd("git", ["hash-object", "-w", input], cd: repo)
    File.rm!(input)
    String.trim(hash)
  end
end

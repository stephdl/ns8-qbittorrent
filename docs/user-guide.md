# User guide

This guide is for the person who downloads with qBittorrent. Your administrator gives you
the address, like `https://torrent.example.org/`, and the password.

## Log in

Open the address and log in with the user name `admin` and the password. The same login opens
the WebUI and the file page.

## Add a torrent

In the WebUI, click **Add Torrent Link** to paste a magnet link or a link to a `.torrent`
file, or **Add Torrent File** to upload one. The download starts by itself. Unfinished files
stay in a hidden `temp` folder until they are complete.

When your administrator turned it on, you get a mail when a download ends.

## Get the files

Open `https://torrent.example.org/files/`, or the **Open the files** button on the Status page
of the module. If the WebUI login shows up, log in, then open `/files/` again.

The page lists the finished files and folders:

- Click a file to download it.
- Download a whole folder as a zip with its download icon.
- Delete a file or a folder with its trash icon. This cannot be undone.
- Search with the box at the top.

You cannot upload or rename files from this page.

## Fetch the files from a server

Your administrator can let a server fetch the files with rsync. Send the public SSH key of
that server, the `.pub` file, never the private one. The administrator gives you back the
command to run, like:

```sh
rsync -av -e "ssh -p 20013" admin@torrent.example.org:/ ./downloads/
```

Only reading works. Delete the files from the file page or the WebUI.

## Log out

Log out from the WebUI. The file page closes with it.

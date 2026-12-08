// Package lsblk parses the lsblk output the installer relies on. It is pure:
// the engine runs the commands (see engine.Inspect) and hands the bytes here.
package lsblk

import (
	"encoding/json"
	"fmt"
	"strconv"
	"strings"
)

// Disk is one entry of the whole-disk listing.
type Disk struct {
	Name   string
	Size   int64 // bytes
	Model  string
	Serial string
	Tran   string // nvme, sata, usb, ...
	Type   string // disk, rom, loop, ...
}

// Label is how the disk picker shows a disk.
func (d Disk) Label() string {
	parts := []string{"/dev/" + d.Name, GiB(d.Size)}
	if d.Model != "" {
		parts = append(parts, d.Model)
	}
	if d.Serial != "" {
		parts = append(parts, "serial "+d.Serial)
	}
	return strings.Join(parts, "  ")
}

// GiB renders a byte count with one decimal.
func GiB(bytes int64) string {
	return strconv.FormatFloat(float64(bytes)/(1<<30), 'f', 1, 64) + " GiB"
}

type blockDevice struct {
	Name        string        `json:"name"`
	Size        int64         `json:"size"`
	Model       string        `json:"model"`
	Serial      string        `json:"serial"`
	Tran        string        `json:"tran"`
	Type        string        `json:"type"`
	Mountpoints []string      `json:"mountpoints"`
	Children    []blockDevice `json:"children"`
}

type listing struct {
	Blockdevices []blockDevice `json:"blockdevices"`
}

// ParseDisks parses the output of DisksArgv.
func ParseDisks(data []byte) ([]Disk, error) {
	var l listing
	if err := json.Unmarshal(data, &l); err != nil {
		return nil, fmt.Errorf("lsblk listing: %w", err)
	}
	disks := make([]Disk, 0, len(l.Blockdevices))
	for _, b := range l.Blockdevices {
		if b.Name == "" {
			continue
		}
		disks = append(disks, Disk{Name: b.Name, Size: b.Size, Model: b.Model, Serial: b.Serial, Tran: b.Tran, Type: b.Type})
	}
	return disks, nil
}

// ParseMounts parses the output of MountsArgv and returns every mount point
// on the device or on one of its partitions.
func ParseMounts(data []byte) ([]string, error) {
	var l listing
	if err := json.Unmarshal(data, &l); err != nil {
		return nil, fmt.Errorf("lsblk mount list: %w", err)
	}
	var mounts []string
	var walk func([]blockDevice)
	walk = func(devs []blockDevice) {
		for _, b := range devs {
			for _, m := range b.Mountpoints {
				if m != "" && m != "[SWAP]" {
					mounts = append(mounts, m)
				}
			}
			walk(b.Children)
		}
	}
	walk(l.Blockdevices)
	return mounts, nil
}

// ParseSize parses the output of SizeArgv.
func ParseSize(data []byte) (int64, error) {
	n, err := strconv.ParseInt(strings.TrimSpace(string(data)), 10, 64)
	if err != nil {
		return 0, fmt.Errorf("lsblk size %q: %w", strings.TrimSpace(string(data)), err)
	}
	return n, nil
}

// ParseName parses one bare name from lsblk's -n output (PKNAME), or "".
func ParseName(data []byte) string {
	return strings.TrimSpace(string(data))
}

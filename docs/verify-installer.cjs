// 从独立可信来源取得本脚本。仅离线验证，不启动安装程序。
// node verify-installer.cjs [附件所在文件夹] [目标版本，如 v0.6.67]
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const key = Buffer.from('YImiAfhD+6UgmVX+QGLCBE/ndXB/D0oyj8RqJp9+sA4=', 'base64');
const fingerprint = 'ae60569486ee75fbe538102f53c5c5da7e673b7f51b2bc6bf0596e9a95627e2f';
const setup = 'R3E-Toolbox-Setup.exe';

async function verify(folder = __dirname, tag = 'v0.6.67') {
    if (process.argv.length > 4 || !/^v?(?:0|[1-9]\d{0,8})(?:\.(?:0|[1-9]\d{0,8})){2}$/.test(tag)) {
        throw new Error('请指定正式版本号，例如 v0.6.67。');
    }
    tag = 'v' + tag.replace(/^v/, '');
    if (tag.startsWith('v0.') && Number(tag.split('.')[1]) < 5) {
        throw new Error('仅支持采用三个附件的工具箱 v0.5.0 及以上版本。');
    }
    if (crypto.createHash('sha256').update(key).digest('hex') !== fingerprint) {
        throw new Error('脚本所附的发布公钥与预期不符。');
    }
    const publicKey = crypto.createPublicKey({
        format: 'der', type: 'spki',
        key: Buffer.concat([Buffer.from('302a300506032b6570032100', 'hex'), key])
    });
    const dir = path.resolve(folder);
    if (dir.startsWith('\\\\')) throw new Error('请使用本地文件夹。');
    for (let current = dir; ; current = path.dirname(current)) {
        if (!fs.lstatSync(current).isDirectory()) throw new Error('请使用没有重定向的本地文件夹。');
        if (current === path.dirname(current)) break;
    }
    function file(name, size) {
        const filename = path.join(dir, name);
        const info = fs.lstatSync(filename);
        if (!info.isFile() || (size !== undefined && info.size !== size)) throw new Error(name + ' 文件类型或长度异常。');
        return filename;
    }

    const header = '# R3E release ' + tag + '\n';
    const end = '  ' + setup + '\n';
    const sums = fs.readFileSync(file('SHA256SUMS.txt', header.length + 64 + end.length));
    const signature = fs.readFileSync(file('SHA256SUMS.sig', 64));
    const signed = Buffer.concat([Buffer.from('R3E release manifest\0', 'ascii'), sums]);
    if (!crypto.verify(null, signed, publicKey, signature)) throw new Error('清单的 Ed25519 签名无效。');

    const hash = crypto.createHash('sha256');
    for await (const chunk of fs.createReadStream(file(setup))) hash.update(chunk);
    const digest = hash.digest('hex');
    if (!sums.equals(Buffer.from(header + digest + end, 'ascii'))) {
        throw new Error('签名清单与目标版本或安装包内容不符。');
    }
    console.log('通过  R3E 工具箱 ' + tag + ' 的 Ed25519 签名、版本号和安装包摘要均有效。未运行安装包。');
    console.log('发布公钥 SHA-256  ' + fingerprint);
    console.log('安装包 SHA-256  ' + digest);
}

verify(...process.argv.slice(2)).catch(error => {
    console.error('校验失败。请勿运行安装包。' + error.message);
    process.exitCode = 1;
});

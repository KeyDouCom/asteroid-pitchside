#ifndef HTTPFETCHER_H
#define HTTPFETCHER_H

#include <QObject>
#include <QPointer>
#include <QString>
#include <QUrl>
#include <QMetaObject>
#include <QAtomicInt>
#include <curl/curl.h>
#include <fstream>
#include <sstream>
#include <string>
#include <thread>

class HttpFetcher : public QObject
{
    Q_OBJECT
public:
    explicit HttpFetcher(QObject *parent = nullptr) : QObject(parent) {
        curl_global_init(CURL_GLOBAL_DEFAULT);
    }

    ~HttpFetcher() override = default;

    Q_INVOKABLE int get(const QString &url) {
        const int reqId = ++m_nextId;
        const std::string targetUrl = url.toUtf8().toStdString();
        const QByteArray encoded = QUrl::toPercentEncoding(url);
        const std::string proxyUrl = "http://127.0.0.1:8765/proxy?url=" + encoded.toStdString();

        QPointer<HttpFetcher> self(this);
        std::thread([self, reqId, targetUrl, proxyUrl]() {
            long code = 0;
            std::string body;
            CURLcode rc = CURLE_COULDNT_CONNECT;

            // Only attempt direct Wi-Fi fetch if the watch actually has a default internet route.
            // This avoids a 30s synchronous glibc DNS timeout when Wi-Fi is off!
            if (hasDefaultRoute()) {
                rc = performGet(targetUrl, 3L, 8L, code, body);
                if (rc == CURLE_OK && code >= 200 && code < 300) {
                    deliver(self, reqId, true, QString::fromUtf8(body.data(), static_cast<int>(body.size())), QString());
                    return;
                }
            }

            // If direct Wi-Fi failed (no route / DNS / timeout), automatically fall back to BLE Bridge
            if (rc != CURLE_OK || code == 0) {
                long pCode = 0;
                std::string pBody;
                CURLcode pRc = performGet(proxyUrl, 2L, 30L, pCode, pBody);
                if (pRc == CURLE_OK && pCode >= 200 && pCode < 300) {
                    deliver(self, reqId, true, QString::fromUtf8(pBody.data(), static_cast<int>(pBody.size())), QString());
                } else if (pRc == CURLE_OK && pCode == 503) {
                    deliver(self, reqId, false, QString(), QStringLiteral("Offline — Connect phone or enable Wi-Fi"));
                } else if (pRc == CURLE_OPERATION_TIMEDOUT || (pRc == CURLE_OK && pCode == 504)) {
                    deliver(self, reqId, false, QString(), QStringLiteral("Request timed out — Tap Retry"));
                } else if (pRc == CURLE_COULDNT_CONNECT) {
                    deliver(self, reqId, false, QString(), QStringLiteral("Offline — Wi-Fi off / BLE Bridge not installed"));
                } else if (pRc != CURLE_OK) {
                    deliver(self, reqId, false, QString(), QStringLiteral("Network error — Tap Retry"));
                } else {
                    deliver(self, reqId, false, QString(), QStringLiteral("HTTP %1").arg(pCode));
                }
                return;
            }

            deliver(self, reqId, false, QString(), QStringLiteral("HTTP %1").arg(code));
        }).detach();

        return reqId;
    }

signals:
    void finished(int reqId, bool ok, const QString &body, const QString &error);

private:
    QAtomicInt m_nextId{0};

    static bool hasDefaultRoute() {
        std::ifstream f("/proc/net/route");
        std::string line;
        if (!std::getline(f, line)) return false; // skip header
        while (std::getline(f, line)) {
            std::istringstream iss(line);
            std::string iface, dest, gw;
            unsigned int flags = 0;
            if (iss >> iface >> dest >> gw >> std::hex >> flags) {
                // Destination 00000000 + RTF_UP (0x1) + RTF_GATEWAY (0x2)
                if (dest == "00000000" && (flags & 0x3) == 0x3) {
                    return true;
                }
            }
        }
        return false;
    }

    static size_t writeCb(void *contents, size_t size, size_t nmemb, void *userp) {
        const size_t total = size * nmemb;
        auto *out = static_cast<std::string *>(userp);
        out->append(static_cast<const char *>(contents), total);
        return total;
    }

    static CURLcode performGet(const std::string &url, long connectTimeout, long totalTimeout, long &httpCode, std::string &body) {
        httpCode = 0;
        body.clear();
        CURL *curl = curl_easy_init();
        if (!curl) return CURLE_FAILED_INIT;

        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, writeCb);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &body);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, connectTimeout);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, totalTimeout);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "AsteroidOS-WatchApp/1.0");

        CURLcode rc = curl_easy_perform(curl);
        if (rc == CURLE_OK) {
            curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &httpCode);
        }
        curl_easy_cleanup(curl);
        return rc;
    }

    static void deliver(QPointer<HttpFetcher> self, int reqId, bool ok, const QString &body, const QString &err) {
        if (!self) return;
        QMetaObject::invokeMethod(self.data(), [self, reqId, ok, body, err]() {
            if (self) emit self->finished(reqId, ok, body, err);
        }, Qt::QueuedConnection);
    }
};

#endif // HTTPFETCHER_H

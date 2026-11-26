<#import "template.ftl" as layout>
<@layout.registrationLayout; section>
    <#if section = "header">
        ${kcSanitize(msg("pageExpiredTitle"))?no_esc}
    <#elseif section = "form">
        <div id="kc-error-message" style="text-align: center; padding: 1rem 0;">
            <p id="instruction1" class="instruction" style="font-size: 1.1rem; color: #475569; line-height: 1.6; margin-bottom: 2rem; font-weight: 500;">
                Sesi login Anda telah kedaluwarsa atau tidak valid.<br/>
                Silakan gunakan tombol di bawah ini untuk mengulang proses masuk secara aman.
            </p>
            <div style="display: flex; justify-content: center; gap: 16px; flex-wrap: wrap;">
                <#if (url.loginRestartUrl)??>
                    <a id="loginRestartLinkBtn" href="${url.loginRestartUrl}" style="display: inline-flex; align-items: center; justify-content: center; padding: 0.75rem 1.75rem; background: linear-gradient(135deg, #06b6d4, #0891b2); color: white; text-decoration: none; border-radius: 10px; font-weight: 700; font-size: 0.9rem; letter-spacing: 0.025em; border: none; box-shadow: 0 4px 14px rgba(6, 182, 212, 0.35); transition: all 0.25s ease-in-out; text-transform: uppercase;">
                        Mulai Ulang Login
                    </a>
                </#if>
                <a id="backToAppBtn" href="${(client.baseUrl)!'http://127.0.0.1:5173/'}" style="display: inline-flex; align-items: center; justify-content: center; padding: 0.75rem 1.75rem; background: #1e293b; color: white; text-decoration: none; border-radius: 10px; font-weight: 700; font-size: 0.9rem; letter-spacing: 0.025em; border: none; box-shadow: 0 4px 14px rgba(30, 41, 59, 0.25); transition: all 0.25s ease-in-out; text-transform: uppercase;">
                    Kembali Ke Aplikasi
                </a>
            </div>
        </div>
    </#if>
</@layout.registrationLayout>
